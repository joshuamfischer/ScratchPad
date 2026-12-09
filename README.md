# ScratchPad

A lightweight, native macOS desktop scratch pad styled like a flippable **3×5 index card** — built with Swift, SwiftUI, and AppKit, syncing notes, tags, and file attachments privately to your own **Google Sheets** and **Google Drive**.

---

## Screenshots

<table>
  <tr>
    <td align="center" width="50%">
      <img src="docs/screenshots/card-front.png" alt="ScratchPad Front — 3x5 Lined Index Card" /><br />
      <sub><strong>Front:</strong> Write, tag, attach files, or dictate notes</sub>
    </td>
    <td align="center" width="50%">
      <img src="docs/screenshots/card-back.png" alt="ScratchPad Back — Searchable Notes Database" /><br />
      <sub><strong>Back:</strong> Flip the corner for multi-term search &amp; multi-tag filtering</sub>
    </td>
  </tr>
</table>

<p align="center">
  <img src="docs/screenshots/settings.png" alt="ScratchPad Settings — 60-Second Google Sheets Setup" width="460" /><br />
  <sub><strong>Settings:</strong> Keychain-encrypted Secret Token &amp; 60-second Google Sheets connection</sub>
</p>

---

## Features

- **Persistent 3×5 Index Card**: Sits as a draggable miniature notecard on your desktop and expands left-to-right from its top-left corner. Runs as a full macOS app (Dock, `⌘Tab`, and Mission Control selectable) with a custom landscape notecard menu bar icon and a smart global shortcut (**`⌃⌥Space`** by default, customizable in Settings).
- **Toggleable Window Layer**: Switch anytime between **Pinned to Desktop** and **Float on Top**.
- **Front — Write & Capture**:
  - Native macOS `NSTextView` aligned to lined index card rules with smooth trackpad scrolling, red-underline continuous spellcheck, grammar checking, and right-click corrections.
  - **Hybrid Synced Tags**: Select multiple tags from the bottom dropdown (active tags move to the left as color-coded removable pills) or create/delete tags inline. Cached locally for zero latency and synced to a `Tags` tab in Google Sheets.
  - **Attachments (20 MB total cap)**: Attach files via the paperclip picker, drag-and-drop onto the card, or paste screenshots (`⌘V`). Files upload privately to a `ScratchPad Attachments` folder in your Google Drive and appear as immediately clickable filenames in your Google Sheet.
  - **Native Dictation**: Live speech-to-text powered by macOS `SFSpeechRecognizer` (automatically stops before system sleep so it never keeps your Mac awake).
  - **Offline Queue**: Notes captured offline (or before connecting Google Sheets) are stored locally and auto-sync when connected.
- **Back — Flippable Notes Database**:
  - Click the peeled top-right corner to flip the 3×5 card over in 3D.
  - **Multi-Term AND Search** (space or comma separated) across note text, tags, dates, times, and attachment names.
  - **Multi-Tag AND Filter** matching the front tag picker — selected filter tags move to the left as removable pills.
  - One-click copy, clickable Google Drive attachment links, and quick open in Google Sheets.

---

## Install (macOS 14+)

### Option 1: Download from Releases
1. Download **`ScratchPad-1.0.0.dmg`** from the [Releases](https://github.com/joshuamfischer/ScratchPad/releases) page.
2. Open the `.dmg` and drag **ScratchPad.app** into **Applications**.
3. **First launch (ad-hoc signed personal build):** Because this open-source build is not notarized with a paid Apple Developer ID certificate, macOS Gatekeeper may warn you on first launch. Open it by right-clicking **ScratchPad.app → Open** (or **System Settings → Privacy & Security → Open Anyway**).

### Option 2: Build from Source
Requires macOS 14+ and Xcode Command Line Tools (`xcode-select --install`):
```bash
git clone https://github.com/joshuamfischer/ScratchPad.git
cd ScratchPad
./scripts/build_app.sh
cp -R dist/ScratchPad.app /Applications/
open /Applications/ScratchPad.app
```

To build a downloadable `.dmg` and `.zip` release archive:
```bash
./scripts/package_dmg.sh
```

---

## Connect Your Own Google Sheet (60 Seconds)

ScratchPad never uses a shared server — every user connects directly to their **own private Google Sheet and Google Drive** via Google Apps Script:

1. Open **ScratchPad Settings** (`⌘,` or menu bar icon → **Settings…**).
2. Click **Create Sheet** (or open an existing Google Sheet), then go to **Extensions → Apps Script**.
3. Click **Copy Ready-to-Paste Script** in ScratchPad Settings (this automatically embeds your unique Keychain-generated Secret Token into `Code.gs`) and replace the default editor code.
4. Click **Save**, select `setupDatabase` in the toolbar, and click **Run** once to create the `Notes` (`Date | Time | Note | Tags | Attachments`) and `Tags` tabs and authorize Sheet + Drive access.
5. Click **Deploy → New deployment → Web app**:
   - **Execute as:** Me
   - **Who has access:** Anyone
6. Copy the **Web App URL**, paste it into **ScratchPad Settings**, and click **Test Connection & Sync**.

---

## Security & Privacy

- **Zero hardcoded credentials or personal data** in the source code — each user configures their own Apps Script Web App URL and unique Secret Token locally.
- **macOS Keychain**: Your Secret Token is stored encrypted in the macOS Keychain (`kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly`), never in plaintext preference files.
- **HTTPS POST-only authentication**: All requests (including `ping` and `sync`) send the secret token exclusively inside the HTTPS JSON request body — never in URL query parameters.
- **Fail-closed backend**: `Code.gs` rejects all requests unless `SECRET_TOKEN` is configured and passes a constant-time comparison check.
- **Private local cache**: Offline queue and local caches in `~/Library/Application Support/ScratchPad` are restricted to user-only permissions (`0700` directory, `0600` files).

---

## License

MIT License — see [LICENSE](LICENSE).
