import AppKit
import ServiceManagement
import SwiftUI

struct SettingsView: View {
    @ObservedObject var store: ScratchPadStore

    @State private var connectionMessage: String?
    @State private var connectionIsError: Bool = false
    @State private var isTesting: Bool = false
    @State private var copiedScript: Bool = false
    @State private var copiedSecret: Bool = false
    @State private var newTagText: String = ""
    @State private var launchAtLogin: Bool = (SMAppService.mainApp.status == .enabled)

    var body: some View {
        TabView {
            googleSheetsTab
                .tabItem {
                    Label("Google Sheets", systemImage: "tablecells")
                }

            behaviorTab
                .tabItem {
                    Label("Desktop & Hotkey", systemImage: "macwindow")
                }

            tagsTab
                .tabItem {
                    Label("Tags", systemImage: "tag")
                }
        }
        .padding(18)
        .frame(width: 550, height: 490)
    }

    // MARK: - Google Sheets Tab

    private var googleSheetsTab: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Google Sheets & Drive Sync")
                            .font(.headline)
                        Text("Notes append to your private Sheet; attachments upload to your Google Drive.")
                            .font(.caption)
                            .foregroundColor(.secondary)
                    }
                    Spacer()
                    Button {
                        if let url = URL(string: store.effectiveSheetURL) {
                            NSWorkspace.shared.open(url)
                        }
                    } label: {
                        Label(
                            store.sheetURL.isEmpty ? "Create Sheet" : "Open Sheet",
                            systemImage: "arrow.up.right.square"
                        )
                    }
                    .controlSize(.small)
                }

                Divider()

                // 60-Second Setup Guide
                VStack(alignment: .leading, spacing: 6) {
                    Text("One-Time 60-Second Setup")
                        .font(.subheadline.bold())

                    Text("1. Open your Google Sheet (or click **Create Sheet** above), then open **Extensions → Apps Script**.")
                    Text("2. Click **Copy Ready-to-Paste Script** below and replace everything in `Code.gs`.")
                    Text("3. Click **Save**, select `setupDatabase` in the toolbar, and click **Run** once to grant Sheet + Drive access.")
                    Text("4. Click **Deploy → New deployment → Web app** (*Execute as: Me*, *Who has access: Anyone*) and paste the Web App URL below.")

                    HStack(spacing: 10) {
                        Button {
                            NSPasteboard.general.clearContents()
                            NSPasteboard.general.setString(store.readyToPasteAppsScript(), forType: .string)
                            copiedScript = true
                            Task {
                                try? await Task.sleep(nanoseconds: 2_000_000_000)
                                copiedScript = false
                            }
                        } label: {
                            Label(
                                copiedScript ? "Copied Script!" : "Copy Ready-to-Paste Script",
                                systemImage: copiedScript ? "checkmark" : "doc.on.clipboard"
                            )
                        }
                        .buttonStyle(.borderedProminent)
                        .controlSize(.small)

                        Text("(Your Keychain Secret Token is pre-filled)")
                            .font(.caption)
                            .foregroundColor(.secondary)
                    }
                    .padding(.top, 4)
                }
                .font(.caption)
                .padding(12)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(
                    RoundedRectangle(cornerRadius: 8)
                        .fill(Color.accentColor.opacity(0.08))
                )

                // Web App URL
                VStack(alignment: .leading, spacing: 4) {
                    Text("Apps Script Web App URL (HTTPS)")
                        .font(.caption.bold())
                    TextField("https://script.google.com/macros/s/…/exec", text: $store.webAppURL)
                        .textFieldStyle(.roundedBorder)
                        .font(.system(size: 12, design: .monospaced))
                }

                // Keychain-backed Secret Token
                VStack(alignment: .leading, spacing: 4) {
                    HStack(spacing: 5) {
                        Text("Secret Token")
                            .font(.caption.bold())
                        Label("Stored in macOS Keychain", systemImage: "lock.fill")
                            .font(.caption2)
                            .foregroundColor(.secondary)
                    }
                    HStack(spacing: 6) {
                        TextField("Secret token", text: $store.secretToken)
                            .textFieldStyle(.roundedBorder)
                            .font(.system(size: 12, design: .monospaced))

                        Button(copiedSecret ? "Copied" : "Copy") {
                            NSPasteboard.general.clearContents()
                            NSPasteboard.general.setString(store.secretToken, forType: .string)
                            copiedSecret = true
                            Task {
                                try? await Task.sleep(nanoseconds: 1_500_000_000)
                                copiedSecret = false
                            }
                        }
                        .controlSize(.small)

                        Button("Regenerate") {
                            store.regenerateSecret()
                        }
                        .controlSize(.small)
                    }
                }

                // Test Connection & Sync
                HStack(spacing: 10) {
                    Button {
                        testNow()
                    } label: {
                        HStack(spacing: 5) {
                            if isTesting {
                                ProgressView().controlSize(.small).scaleEffect(0.75)
                            }
                            Text(isTesting ? "Testing…" : "Test Connection & Sync")
                        }
                    }
                    .disabled(isTesting)

                    if let msg = connectionMessage {
                        Label(msg, systemImage: connectionIsError ? "exclamationmark.triangle.fill" : "checkmark.circle.fill")
                            .font(.caption)
                            .foregroundColor(connectionIsError ? .red : .green)
                            .lineLimit(2)
                    }
                }
                .padding(.top, 2)
            }
            .padding(4)
        }
    }

    // MARK: - Behavior & Hotkey Tab

    private var behaviorTab: some View {
        Form {
            Section("Desktop Notecard") {
                Toggle("Show persistent 3×5 card icon on desktop", isOn: $store.showDesktopIcon)

                Picker("Window layer", selection: $store.pinMode) {
                    ForEach(WindowPinMode.allCases) { mode in
                        Text(mode.label).tag(mode)
                    }
                }
                .pickerStyle(.segmented)

                Text("You can also switch between Pinned to Desktop and Float on Top anytime using the button on the card header or menu bar.")
                    .font(.caption)
                    .foregroundColor(.secondary)
            }

            Section("Global Keyboard Shortcut") {
                Picker("Toggle ScratchPad", selection: $store.hotkeyPreset) {
                    ForEach(HotkeyPreset.allCases) { preset in
                        Text("\(preset.displayLabel) — \(preset.description)").tag(preset)
                    }
                }

                Text("Resurfaces and focuses ScratchPad on the first press if it's behind another window, or collapses it when already active.")
                    .font(.caption)
                    .foregroundColor(.secondary)
            }

            Section("Startup") {
                Toggle("Launch ScratchPad automatically at login", isOn: $launchAtLogin)
                    .onChange(of: launchAtLogin) { _, enabled in
                        do {
                            if enabled {
                                try SMAppService.mainApp.register()
                            } else {
                                try SMAppService.mainApp.unregister()
                            }
                        } catch {
                            launchAtLogin = (SMAppService.mainApp.status == .enabled)
                        }
                    }
            }
        }
        .formStyle(.grouped)
    }

    // MARK: - Tags Tab

    private var tagsTab: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Hybrid Synced Tags")
                .font(.headline)
            Text("Tags are cached locally for instant autocomplete and synced with the `Tags` tab in your Google Sheet.")
                .font(.caption)
                .foregroundColor(.secondary)

            HStack(spacing: 8) {
                TextField("New tag name…", text: $newTagText)
                    .textFieldStyle(.roundedBorder)
                    .onSubmit { addTagNow() }

                Button("Add Tag") { addTagNow() }
                    .disabled(newTagText.trimmingCharacters(in: .whitespaces).isEmpty)
            }

            List {
                ForEach(store.tags, id: \.self) { tag in
                    HStack {
                        TagPillView(tag: tag)
                        Spacer()
                        Button(role: .destructive) {
                            store.deleteTag(tag)
                        } label: {
                            Image(systemName: "trash")
                                .foregroundColor(.secondary)
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
            .listStyle(.inset)
            .clipShape(RoundedRectangle(cornerRadius: 8))
        }
    }

    private func addTagNow() {
        store.addTag(newTagText)
        newTagText = ""
    }

    private func testNow() {
        isTesting = true
        connectionMessage = nil
        Task {
            let result = await store.testConnection()
            isTesting = false
            switch result {
            case .success(let msg):
                connectionMessage = msg
                connectionIsError = false
            case .failure(let err):
                connectionMessage = err.localizedDescription
                connectionIsError = true
            }
        }
    }
}
