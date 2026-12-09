import Foundation
import SwiftUI

@MainActor
final class ScratchPadStore: ObservableObject {
    // MARK: - Published Settings & State

    @Published var webAppURL: String {
        didSet { UserDefaults.standard.set(webAppURL, forKey: Keys.webAppURL) }
    }

    /// Stored encrypted in macOS Keychain (never written to plaintext UserDefaults).
    @Published var secretToken: String {
        didSet { KeychainHelper.saveSecretToken(secretToken) }
    }

    @Published var sheetURL: String {
        didSet { UserDefaults.standard.set(sheetURL, forKey: Keys.sheetURL) }
    }

    @Published var pinMode: WindowPinMode {
        didSet {
            UserDefaults.standard.set(pinMode.rawValue, forKey: Keys.pinMode)
            onPinModeChanged?(pinMode)
        }
    }

    @Published var hotkeyPreset: HotkeyPreset {
        didSet {
            UserDefaults.standard.set(hotkeyPreset.rawValue, forKey: Keys.hotkeyPreset)
            onHotkeyChanged?(hotkeyPreset)
        }
    }

    @Published var showDesktopIcon: Bool {
        didSet {
            UserDefaults.standard.set(showDesktopIcon, forKey: Keys.showDesktopIcon)
            onShowDesktopIconChanged?(showDesktopIcon)
        }
    }

    @Published var tags: [String] = []
    @Published var remoteNotes: [NoteEntry] = []
    @Published var pendingQueue: [PendingNotePayload] = []

    @Published var isSyncing: Bool = false
    @Published var isSending: Bool = false
    @Published var lastSyncedAt: Date?
    @Published var statusBanner: String?
    @Published var isBannerError: Bool = false

    @Published var isExpanded: Bool = false
    @Published var isFlipped: Bool = false

    // Callbacks wired by AppDelegate
    var onPinModeChanged: ((WindowPinMode) -> Void)?
    var onHotkeyChanged: ((HotkeyPreset) -> Void)?
    var onShowDesktopIconChanged: ((Bool) -> Void)?
    var onExpandStateChanged: ((Bool) -> Void)?

    private enum Keys {
        static let webAppURL = "scratchpad.webAppURL"
        static let legacySecretToken = "scratchpad.secretToken"
        static let sheetURL = "scratchpad.sheetURL"
        static let pinMode = "scratchpad.pinMode"
        static let hotkeyPreset = "scratchpad.hotkeyPreset"
        static let showDesktopIcon = "scratchpad.showDesktopIcon"
    }

    private let appSupportDir: URL
    private let tagsFileURL: URL
    private let notesCacheURL: URL
    private let pendingQueueURL: URL

    var isConfigured: Bool {
        let trimmed = webAppURL.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.hasPrefix("https://")
    }

    var effectiveSheetURL: String {
        let trimmed = sheetURL.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? AppConstants.newSheetURL : trimmed
    }

    var allDisplayNotes: [NoteEntry] {
        let pendingEntries: [NoteEntry] = pendingQueue.reversed().map { item in
            NoteEntry(
                id: item.id,
                rowNumber: nil,
                date: item.date,
                time: item.time,
                note: item.note,
                tags: item.tags,
                attachments: item.attachments.map { AttachmentLink(name: $0.name, url: "") },
                isPending: true
            )
        }
        return pendingEntries + remoteNotes
    }

    init() {
        let fm = FileManager.default
        let base = fm.urls(for: .applicationSupportDirectory, in: .userDomainMask).first!
            .appendingPathComponent("ScratchPad", isDirectory: true)

        try? fm.createDirectory(
            at: base,
            withIntermediateDirectories: true,
            attributes: [.posixPermissions: 0o700]
        )
        try? fm.setAttributes([.posixPermissions: 0o700], ofItemAtPath: base.path)

        self.appSupportDir = base
        self.tagsFileURL = base.appendingPathComponent("tags.json")
        self.notesCacheURL = base.appendingPathComponent("notes_cache.json")
        self.pendingQueueURL = base.appendingPathComponent("pending_queue.json")

        let defaults = UserDefaults.standard
        self.webAppURL = defaults.string(forKey: Keys.webAppURL) ?? ""
        self.sheetURL = defaults.string(forKey: Keys.sheetURL) ?? ""

        // Load secret token from Keychain; migrate & scrub any legacy UserDefaults secret.
        if let keychainSecret = KeychainHelper.loadSecretToken() {
            self.secretToken = keychainSecret
            defaults.removeObject(forKey: Keys.legacySecretToken)
        } else if let legacySecret = defaults.string(forKey: Keys.legacySecretToken), !legacySecret.isEmpty {
            self.secretToken = legacySecret
            KeychainHelper.saveSecretToken(legacySecret)
            defaults.removeObject(forKey: Keys.legacySecretToken)
        } else {
            let generated = Self.generateSecretToken()
            self.secretToken = generated
            KeychainHelper.saveSecretToken(generated)
        }

        self.pinMode = WindowPinMode(rawValue: defaults.string(forKey: Keys.pinMode) ?? "") ?? .desktop
        self.hotkeyPreset = HotkeyPreset(rawValue: defaults.string(forKey: Keys.hotkeyPreset) ?? "") ?? .ctrlOptSpace

        if defaults.object(forKey: Keys.showDesktopIcon) == nil {
            defaults.set(true, forKey: Keys.showDesktopIcon)
        }
        self.showDesktopIcon = defaults.bool(forKey: Keys.showDesktopIcon)

        loadLocalState()

        if isConfigured {
            Task {
                await syncAll()
            }
        }
    }

    // MARK: - Window Controls

    func setExpanded(_ expanded: Bool, flipToBack: Bool? = nil) {
        if let flipToBack {
            isFlipped = flipToBack
        }
        isExpanded = expanded
        onExpandStateChanged?(expanded)
        if expanded && isFlipped && isConfigured {
            Task { await syncAll() }
        }
    }

    func toggleExpanded() {
        setExpanded(!isExpanded)
    }

    func togglePinMode() {
        pinMode = (pinMode == .desktop) ? .floating : .desktop
    }

    // MARK: - Local Private Persistence (0600 permissions)

    private func loadLocalState() {
        if let data = try? Data(contentsOf: tagsFileURL),
           let decoded = try? JSONDecoder().decode([String].self, from: data),
           !decoded.isEmpty {
            self.tags = decoded
        } else {
            self.tags = AppConstants.defaultTags
            saveLocalTags()
        }

        if let data = try? Data(contentsOf: notesCacheURL),
           let decoded = try? JSONDecoder().decode([NoteEntry].self, from: data) {
            self.remoteNotes = decoded
        }

        if let data = try? Data(contentsOf: pendingQueueURL),
           let decoded = try? JSONDecoder().decode([PendingNotePayload].self, from: data) {
            self.pendingQueue = decoded
        }
    }

    private func writePrivateFile(_ data: Data, to url: URL) {
        try? data.write(to: url, options: .atomic)
        try? FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: url.path)
    }

    private func saveLocalTags() {
        if let data = try? JSONEncoder().encode(tags) {
            writePrivateFile(data, to: tagsFileURL)
        }
    }

    private func saveLocalNotesCache() {
        if let data = try? JSONEncoder().encode(remoteNotes) {
            writePrivateFile(data, to: notesCacheURL)
        }
    }

    private func savePendingQueue() {
        if let data = try? JSONEncoder().encode(pendingQueue) {
            writePrivateFile(data, to: pendingQueueURL)
        }
    }

    // MARK: - Hybrid Tag Management

    @discardableResult
    func addTag(_ rawTag: String) -> String? {
        let clean = rawTag.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !clean.isEmpty else { return nil }

        if let existing = tags.first(where: { $0.caseInsensitiveCompare(clean) == .orderedSame }) {
            return existing
        }

        tags.append(clean)
        saveLocalTags()

        if isConfigured {
            Task {
                _ = try? await postJSON([
                    "secret": secretToken,
                    "action": "addTag",
                    "tag": clean
                ])
            }
        }
        return clean
    }

    func deleteTag(_ tag: String) {
        tags.removeAll { $0.caseInsensitiveCompare(tag) == .orderedSame }
        saveLocalTags()

        if isConfigured {
            Task {
                _ = try? await postJSON([
                    "secret": secretToken,
                    "action": "deleteTag",
                    "tag": tag
                ])
            }
        }
    }

    // MARK: - Send Note + Attachments

    func sendNote(text: String, selectedTags: [String], attachments: [DraftAttachment]) async -> Bool {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty || !attachments.isEmpty else { return false }

        let totalBytes = attachments.reduce(0) { $0 + $1.sizeBytes }
        if totalBytes > AppConstants.maxTotalAttachmentBytes {
            flashBanner("Attachments exceed the 20 MB limit.", isError: true)
            return false
        }

        for t in selectedTags {
            if !tags.contains(where: { $0.caseInsensitiveCompare(t) == .orderedSame }) {
                tags.append(t)
            }
        }
        saveLocalTags()

        let now = Date()
        let dateStr = Self.dateFormatter.string(from: now)
        let timeStr = Self.timeFormatter.string(from: now)

        let payloadAttachments = attachments.map {
            PendingAttachmentPayload(
                name: $0.name,
                mimeType: $0.mimeType,
                base64: $0.data.base64EncodedString()
            )
        }

        let pending = PendingNotePayload(
            id: "local-" + UUID().uuidString,
            date: dateStr,
            time: timeStr,
            note: trimmed,
            tags: selectedTags,
            attachments: payloadAttachments,
            createdAt: now
        )

        guard isConfigured else {
            pendingQueue.append(pending)
            savePendingQueue()
            flashBanner("Saved locally (connect Google Sheet in Settings to sync)", isError: false)
            return true
        }

        isSending = true
        defer { isSending = false }

        do {
            let entry = try await uploadPendingPayload(pending)
            remoteNotes.insert(entry, at: 0)
            saveLocalNotesCache()
            lastSyncedAt = Date()
            flashBanner("Saved to Google Sheets", isError: false)
            if !pendingQueue.isEmpty {
                Task { await flushPendingQueue() }
            }
            return true
        } catch {
            pendingQueue.append(pending)
            savePendingQueue()
            flashBanner("Offline — queued locally (will sync automatically)", isError: true)
            return true
        }
    }

    // MARK: - Sync & Queue Flushing (HTTPS POST only — secret never in URLs)

    func syncAll() async {
        guard isConfigured else { return }
        guard !isSyncing else { return }
        isSyncing = true
        defer { isSyncing = false }

        await flushPendingQueue()

        do {
            let data = try await postJSON([
                "secret": secretToken,
                "action": "sync"
            ])

            let decoded = try JSONDecoder().decode(SyncResponse.self, from: data)
            guard decoded.ok else {
                if let err = decoded.error {
                    flashBanner(err, isError: true)
                }
                return
            }

            if let fetchedNotes = decoded.notes {
                self.remoteNotes = fetchedNotes
                saveLocalNotesCache()
            }

            if let remoteTags = decoded.tags, !remoteTags.isEmpty {
                var merged = remoteTags
                var missingOnRemote: [String] = []
                for localTag in self.tags {
                    if !merged.contains(where: { $0.caseInsensitiveCompare(localTag) == .orderedSame }) {
                        merged.append(localTag)
                        missingOnRemote.append(localTag)
                    }
                }
                self.tags = merged
                saveLocalTags()

                for tag in missingOnRemote {
                    _ = try? await postJSON([
                        "secret": secretToken,
                        "action": "addTag",
                        "tag": tag
                    ])
                }
            }

            if let urlStr = decoded.sheetUrl, !urlStr.isEmpty {
                self.sheetURL = urlStr
            }

            self.lastSyncedAt = Date()
        } catch {
            flashBanner("Sync failed: \(error.localizedDescription)", isError: true)
        }
    }

    func flushPendingQueue() async {
        guard isConfigured, !pendingQueue.isEmpty else { return }
        var remaining: [PendingNotePayload] = []

        for item in pendingQueue {
            do {
                let entry = try await uploadPendingPayload(item)
                remoteNotes.insert(entry, at: 0)
            } catch {
                remaining.append(item)
            }
        }

        pendingQueue = remaining
        savePendingQueue()
        saveLocalNotesCache()
    }

    func testConnection() async -> Result<String, Error> {
        guard isConfigured else {
            return .failure(NSError(
                domain: "ScratchPad",
                code: 1,
                userInfo: [NSLocalizedDescriptionKey: "Paste your HTTPS Google Apps Script Web App URL first."]
            ))
        }
        do {
            let data = try await postJSON([
                "secret": secretToken,
                "action": "ping"
            ])
            let decoded = try JSONDecoder().decode(PingResponse.self, from: data)

            if decoded.ok {
                if let sUrl = decoded.sheetUrl, !sUrl.isEmpty {
                    self.sheetURL = sUrl
                }
                await syncAll()
                let name = decoded.sheetName ?? "Google Sheet"
                return .success("Connected to \"\(name)\"!")
            } else {
                throw NSError(
                    domain: "ScratchPad",
                    code: 3,
                    userInfo: [NSLocalizedDescriptionKey: decoded.error ?? "Connection rejected."]
                )
            }
        } catch {
            return .failure(error)
        }
    }

    // MARK: - Networking

    private func uploadPendingPayload(_ item: PendingNotePayload) async throws -> NoteEntry {
        let attachmentsArr: [[String: Any]] = item.attachments.map {
            [
                "name": $0.name,
                "mimeType": $0.mimeType,
                "base64": $0.base64
            ]
        }

        let body: [String: Any] = [
            "secret": secretToken,
            "action": "addNote",
            "date": item.date,
            "time": item.time,
            "note": item.note,
            "tags": item.tags,
            "attachments": attachmentsArr
        ]

        let data = try await postJSON(body)
        let decoded = try JSONDecoder().decode(AddNoteResponse.self, from: data)
        guard decoded.ok, let entry = decoded.entry else {
            throw NSError(
                domain: "ScratchPad",
                code: 4,
                userInfo: [NSLocalizedDescriptionKey: decoded.error ?? "Failed to save note."]
            )
        }
        if let remoteTags = decoded.tags, !remoteTags.isEmpty {
            self.tags = remoteTags
            saveLocalTags()
        }
        if let sUrl = decoded.sheetUrl, !sUrl.isEmpty {
            self.sheetURL = sUrl
        }
        return entry
    }

    private func postJSON(_ payload: [String: Any]) async throws -> Data {
        let trimmed = webAppURL.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmed.hasPrefix("https://"), let url = URL(string: trimmed) else {
            throw NSError(
                domain: "ScratchPad",
                code: 2,
                userInfo: [NSLocalizedDescriptionKey: "Web App URL must start with https://"]
            )
        }
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("application/json; charset=utf-8", forHTTPHeaderField: "Content-Type")
        request.timeoutInterval = 90
        request.httpBody = try JSONSerialization.data(withJSONObject: payload, options: [])

        let (data, response) = try await URLSession.shared.data(for: request)
        if let http = response as? HTTPURLResponse, http.statusCode >= 400 {
            throw NSError(
                domain: "ScratchPad",
                code: http.statusCode,
                userInfo: [NSLocalizedDescriptionKey: "Server error (HTTP \(http.statusCode))"]
            )
        }
        return data
    }

    // MARK: - Helpers & Tailored Apps Script Generator

    func flashBanner(_ message: String, isError: Bool) {
        statusBanner = message
        isBannerError = isError
        Task {
            try? await Task.sleep(nanoseconds: 3_200_000_000)
            if self.statusBanner == message {
                self.statusBanner = nil
            }
        }
    }

    func regenerateSecret() {
        secretToken = Self.generateSecretToken()
    }

    func readyToPasteAppsScript() -> String {
        let escapedSecret = secretToken.replacingOccurrences(of: "'", with: "\\'")
        if let resourceURL = Bundle.main.url(forResource: "Code", withExtension: "gs"),
           let template = try? String(contentsOf: resourceURL, encoding: .utf8) {
            return template.replacingOccurrences(
                of: "const SECRET_TOKEN = 'CHANGE_ME_TO_MATCH_APP_SECRET';",
                with: "const SECRET_TOKEN = '\(escapedSecret)';"
            )
        }
        return "// Code.gs template missing from app bundle."
    }

    private static func generateSecretToken() -> String {
        let chars = Array("abcdefghijkmnopqrstuvwxyzABCDEFGHJKLMNPQRSTUVWXYZ23456789")
        var bytes = [UInt8](repeating: 0, count: 32)
        _ = SecRandomCopyBytes(kSecRandomDefault, bytes.count, &bytes)
        let suffix = bytes.map { chars[Int($0) % chars.count] }
        return "sp_" + String(suffix)
    }

    private static let dateFormatter: DateFormatter = {
        let df = DateFormatter()
        df.dateFormat = "yyyy-MM-dd"
        return df
    }()

    private static let timeFormatter: DateFormatter = {
        let df = DateFormatter()
        df.dateFormat = "h:mm a"
        return df
    }()
}

// MARK: - API Response Structs

private struct SyncResponse: Codable {
    let ok: Bool
    let notes: [NoteEntry]?
    let tags: [String]?
    let sheetUrl: String?
    let sheetName: String?
    let error: String?
}

private struct AddNoteResponse: Codable {
    let ok: Bool
    let entry: NoteEntry?
    let tags: [String]?
    let sheetUrl: String?
    let error: String?
}

private struct PingResponse: Codable {
    let ok: Bool
    let sheetName: String?
    let sheetUrl: String?
    let folderUrl: String?
    let error: String?
}
