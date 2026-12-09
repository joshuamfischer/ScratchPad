/**
 * ScratchPad — Google Sheets & Google Drive Backend (Google Apps Script)
 *
 * Security & Privacy:
 * - All requests use HTTPS POST with the secret token in the JSON request body (never in URLs).
 * - Fails closed: rejects all requests unless SECRET_TOKEN is configured and matches.
 * - Attachments are stored privately in your own Google Drive folder ("ScratchPad Attachments").
 *
 * One-Time Setup (~60 seconds):
 * 1. Create or open a Google Sheet for your notes (https://sheets.new).
 * 2. Go to Extensions -> Apps Script.
 * 3. Replace the default code with this script (copy via ScratchPad Settings to pre-fill your token).
 * 4. Click Save, select `setupDatabase` in the toolbar, and click Run once to authorize Sheet & Drive.
 * 5. Click Deploy -> New deployment -> Type: Web app:
 *      - Execute as: Me
 *      - Who has access: Anyone
 * 6. Copy the Web App URL into ScratchPad Settings and click "Test Connection & Sync".
 */

const SECRET_TOKEN = 'CHANGE_ME_TO_MATCH_APP_SECRET';
const NOTES_SHEET_NAME = 'Notes';
const TAGS_SHEET_NAME = 'Tags';
const ATTACHMENTS_FOLDER_NAME = 'ScratchPad Attachments';
const ATTACHMENTS_FOLDER_ID = ''; // Optional: leave blank to auto-create/reuse folder by name

const DEFAULT_TAGS = ['Idea', 'To-Do', 'Work', 'Personal', 'Follow-Up'];

/**
 * Run once manually in the Apps Script editor to initialize the Notes & Tags tabs,
 * create the Attachments Drive folder, and grant Google Sheets + Drive permissions.
 */
function setupDatabase() {
  const ss = SpreadsheetApp.getActiveSpreadsheet();
  ensureNotesSheet_(ss);
  ensureTagsSheet_(ss);
  const folder = getOrCreateAttachmentsFolder_();
  Logger.log('Setup complete! Sheet: ' + ss.getUrl());
  Logger.log('Attachments folder: ' + folder.getUrl());
  return {
    sheetUrl: ss.getUrl(),
    folderUrl: folder.getUrl()
  };
}

/**
 * Health check only — does not expose data or accept secrets in URL query parameters.
 */
function doGet() {
  return jsonResponse_({
    ok: false,
    error: 'Use HTTPS POST with a JSON body containing your secret token.'
  });
}

function doPost(e) {
  try {
    if (!e || !e.postData || !e.postData.contents) {
      return jsonResponse_({ ok: false, error: 'Empty request body.' });
    }

    const body = JSON.parse(e.postData.contents);
    if (!isAuthorized_(body.secret)) {
      return jsonResponse_({ ok: false, error: 'Unauthorized: invalid or unconfigured secret token.' });
    }

    const action = String(body.action || '');
    const ss = SpreadsheetApp.getActiveSpreadsheet();
    const notesSheet = ensureNotesSheet_(ss);
    const tagsSheet = ensureTagsSheet_(ss);

    if (action === 'ping') {
      const folder = getOrCreateAttachmentsFolder_();
      return jsonResponse_({
        ok: true,
        sheetName: ss.getName(),
        sheetUrl: ss.getUrl(),
        folderUrl: folder.getUrl()
      });
    }

    if (action === 'sync') {
      return jsonResponse_({
        ok: true,
        notes: readNotes_(notesSheet),
        tags: readTags_(tagsSheet),
        sheetUrl: ss.getUrl(),
        sheetName: ss.getName()
      });
    }

    if (action === 'addNote') {
      const now = new Date();
      const tz = ss.getSpreadsheetTimeZone() || Session.getScriptTimeZone();
      const dateStr = body.date || Utilities.formatDate(now, tz, 'yyyy-MM-dd');
      const timeStr = body.time || Utilities.formatDate(now, tz, 'h:mm a');
      const noteText = String(body.note || '').trim();
      const tags = Array.isArray(body.tags)
        ? body.tags.map(t => String(t).trim()).filter(Boolean)
        : [];

      const uploadedAttachments = [];
      const incomingAttachments = Array.isArray(body.attachments) ? body.attachments : [];

      if (incomingAttachments.length > 0) {
        const folder = getOrCreateAttachmentsFolder_();
        const stamp = Utilities.formatDate(now, tz, 'yyyyMMdd-HHmmss');

        for (let i = 0; i < incomingAttachments.length; i++) {
          const item = incomingAttachments[i];
          if (!item || !item.base64) continue;
          const rawName = sanitizeFilename_(String(item.name || ('attachment-' + (i + 1))));
          const safeName = stamp + '_' + rawName;
          const mimeType = String(item.mimeType || 'application/octet-stream');
          const bytes = Utilities.base64Decode(item.base64);
          const blob = Utilities.newBlob(bytes, mimeType, safeName);
          const file = folder.createFile(blob);
          uploadedAttachments.push({
            name: rawName,
            url: file.getUrl()
          });
        }
      }

      const tagsCell = tags.join(', ');
      const nextRow = notesSheet.getLastRow() + 1;

      // Keep Date & Time as exact plain text so Sheets never reformats them
      notesSheet.getRange(nextRow, 1, 1, 2).setNumberFormat('@');
      notesSheet.getRange(nextRow, 1, 1, 4).setValues([[dateStr, timeStr, noteText, tagsCell]]);

      // Write immediately clickable RichText hyperlinks in the Attachments column
      const attCell = notesSheet.getRange(nextRow, 5);
      if (uploadedAttachments.length > 0) {
        attCell.setRichTextValue(buildAttachmentsRichText_(uploadedAttachments));
      } else {
        attCell.setValue('');
      }

      const fullRow = notesSheet.getRange(nextRow, 1, 1, 5);
      fullRow.setVerticalAlignment('top');
      notesSheet.getRange(nextRow, 3).setWrap(true);
      attCell.setWrap(true);

      // Keep Tags tab synced with any newly used tags
      tags.forEach(tag => addTagIfMissing_(tagsSheet, tag));

      return jsonResponse_({
        ok: true,
        entry: {
          id: 'row-' + nextRow,
          rowNumber: nextRow,
          date: dateStr,
          time: timeStr,
          note: noteText,
          tags: tags,
          attachments: uploadedAttachments
        },
        tags: readTags_(tagsSheet),
        sheetUrl: ss.getUrl()
      });
    }

    if (action === 'addTag') {
      const tag = String(body.tag || '').trim();
      if (tag) {
        addTagIfMissing_(tagsSheet, tag);
      }
      return jsonResponse_({ ok: true, tags: readTags_(tagsSheet) });
    }

    if (action === 'deleteTag') {
      const tag = String(body.tag || '').trim();
      if (tag) {
        removeTag_(tagsSheet, tag);
      }
      return jsonResponse_({ ok: true, tags: readTags_(tagsSheet) });
    }

    return jsonResponse_({ ok: false, error: 'Unknown action: ' + action });
  } catch (err) {
    return jsonResponse_({ ok: false, error: String(err) });
  }
}

// MARK: - Security & Helpers

/**
 * Fails closed: rejects all requests unless SECRET_TOKEN is properly configured
 * and matches using a constant-time comparison.
 */
function isAuthorized_(providedSecret) {
  if (!SECRET_TOKEN || SECRET_TOKEN.indexOf('CHANGE_ME') === 0 || SECRET_TOKEN.length < 12) {
    return false;
  }
  const a = String(providedSecret || '');
  const b = String(SECRET_TOKEN);
  if (a.length !== b.length) return false;
  let diff = 0;
  for (let i = 0; i < a.length; i++) {
    diff |= a.charCodeAt(i) ^ b.charCodeAt(i);
  }
  return diff === 0;
}

function sanitizeFilename_(name) {
  return name.replace(/[\\/:*?"<>|\r\n]+/g, '_').trim() || 'attachment';
}

function buildAttachmentsRichText_(attachments) {
  const names = attachments.map(a => a.name);
  const fullText = names.join('\n');
  const builder = SpreadsheetApp.newRichTextValue().setText(fullText);

  let offset = 0;
  for (let i = 0; i < attachments.length; i++) {
    const item = attachments[i];
    const end = offset + item.name.length;
    if (item.url && end > offset) {
      builder.setLinkUrl(offset, end, item.url);
    }
    offset = end + 1; // +1 for '\n'
  }
  return builder.build();
}

function ensureNotesSheet_(ss) {
  let sheet = ss.getSheetByName(NOTES_SHEET_NAME);
  if (!sheet) {
    const first = ss.getSheets()[0];
    if (first && first.getLastRow() <= 1 && first.getName() !== TAGS_SHEET_NAME) {
      sheet = first;
      sheet.setName(NOTES_SHEET_NAME);
    } else {
      sheet = ss.insertSheet(NOTES_SHEET_NAME, 0);
    }
  }

  const headers = ['Date', 'Time', 'Note', 'Tags', 'Attachments'];
  const firstRowValues = sheet.getLastRow() > 0
    ? sheet.getRange(1, 1, 1, headers.length).getDisplayValues()[0]
    : [];
  const hasHeaders = firstRowValues[0] === 'Date' && firstRowValues[2] === 'Note';

  if (sheet.getLastRow() === 0 || (sheet.getLastRow() === 1 && hasHeaders && sheet.getFrozenRows() === 0)) {
    const headerRange = sheet.getRange(1, 1, 1, headers.length);
    headerRange.setValues([headers]);
    headerRange.setFontWeight('bold');
    headerRange.setBackground('#2D3748');
    headerRange.setFontColor('#FFFFFF');
    sheet.setFrozenRows(1);
    sheet.setColumnWidth(1, 110);
    sheet.setColumnWidth(2, 95);
    sheet.setColumnWidth(3, 440);
    sheet.setColumnWidth(4, 180);
    sheet.setColumnWidth(5, 260);
  }
  return sheet;
}

function ensureTagsSheet_(ss) {
  let sheet = ss.getSheetByName(TAGS_SHEET_NAME);
  if (!sheet) {
    sheet = ss.insertSheet(TAGS_SHEET_NAME);
    const headerRange = sheet.getRange(1, 1, 1, 1);
    headerRange.setValues([['Tag']]);
    headerRange.setFontWeight('bold');
    headerRange.setBackground('#2D3748');
    headerRange.setFontColor('#FFFFFF');
    sheet.setFrozenRows(1);
    sheet.setColumnWidth(1, 200);

    if (DEFAULT_TAGS.length > 0) {
      sheet.getRange(2, 1, DEFAULT_TAGS.length, 1)
        .setValues(DEFAULT_TAGS.map(t => [t]));
    }
  }
  return sheet;
}

function getOrCreateAttachmentsFolder_() {
  if (ATTACHMENTS_FOLDER_ID) {
    try {
      return DriveApp.getFolderById(ATTACHMENTS_FOLDER_ID);
    } catch (_) {
      // Fallback to searching/creating by name
    }
  }
  const existing = DriveApp.getFoldersByName(ATTACHMENTS_FOLDER_NAME);
  if (existing.hasNext()) {
    return existing.next();
  }
  return DriveApp.createFolder(ATTACHMENTS_FOLDER_NAME);
}

function readNotes_(sheet) {
  const lastRow = sheet.getLastRow();
  if (lastRow < 2) return [];

  const rowCount = lastRow - 1;
  const values = sheet.getRange(2, 1, rowCount, 5).getDisplayValues();
  const richAttachments = sheet.getRange(2, 5, rowCount, 1).getRichTextValues();
  const entries = [];

  for (let i = values.length - 1; i >= 0; i--) {
    const row = values[i];
    const date = (row[0] || '').trim();
    const time = (row[1] || '').trim();
    const note = (row[2] || '').trim();
    const tagsStr = (row[3] || '').trim();
    const attText = (row[4] || '').trim();

    if (!date && !time && !note && !attText) continue;

    const tags = tagsStr
      ? tagsStr.split(',').map(s => s.trim()).filter(Boolean)
      : [];

    const attachments = extractAttachments_(richAttachments[i][0], attText);

    entries.push({
      id: 'row-' + (i + 2),
      rowNumber: i + 2,
      date: date,
      time: time,
      note: note,
      tags: tags,
      attachments: attachments
    });
  }
  return entries;
}

function extractAttachments_(richTextVal, fallbackText) {
  const result = [];

  // 1. Prefer RichText hyperlink runs (clean clickable filenames)
  if (richTextVal) {
    const runs = richTextVal.getRuns();
    for (let i = 0; i < runs.length; i++) {
      const run = runs[i];
      const url = run.getLinkUrl();
      if (!url) continue;
      const label = String(run.getText() || '').trim() || ('Attachment ' + (result.length + 1));
      result.push({ name: label, url: url });
    }
    if (result.length > 0) return result;
  }

  // 2. Fallback for legacy plain-text cells containing raw URLs
  if (!fallbackText) return [];
  const lines = fallbackText.split(/\r?\n/).map(l => l.trim()).filter(Boolean);
  for (let i = 0; i < lines.length; i++) {
    const line = lines[i];
    const urlMatch = line.match(/https?:\/\/\S+/);
    if (!urlMatch) continue;
    const url = urlMatch[0];
    let name = line.replace(url, '').replace(/[\u2014\-:|]+/g, '').trim();
    if (!name) name = 'Attachment ' + (i + 1);
    result.push({ name: name, url: url });
  }
  return result;
}

function readTags_(sheet) {
  const lastRow = sheet.getLastRow();
  if (lastRow < 2) return [];
  const values = sheet.getRange(2, 1, lastRow - 1, 1).getDisplayValues();
  const seen = {};
  const tags = [];
  for (let i = 0; i < values.length; i++) {
    const t = String(values[i][0] || '').trim();
    const key = t.toLowerCase();
    if (t && !seen[key]) {
      seen[key] = true;
      tags.push(t);
    }
  }
  return tags;
}

function addTagIfMissing_(sheet, tag) {
  const clean = String(tag || '').trim();
  if (!clean) return;
  const existing = readTags_(sheet);
  if (existing.some(t => t.toLowerCase() === clean.toLowerCase())) return;
  sheet.appendRow([clean]);
}

function removeTag_(sheet, tag) {
  const target = String(tag || '').trim().toLowerCase();
  if (!target) return;
  const lastRow = sheet.getLastRow();
  if (lastRow < 2) return;
  const values = sheet.getRange(2, 1, lastRow - 1, 1).getDisplayValues();
  for (let i = values.length - 1; i >= 0; i--) {
    if (String(values[i][0] || '').trim().toLowerCase() === target) {
      sheet.deleteRow(i + 2);
    }
  }
}

function jsonResponse_(obj) {
  return ContentService
    .createTextOutput(JSON.stringify(obj))
    .setMimeType(ContentService.MimeType.JSON);
}
