import AppKit
import SwiftUI
import UniformTypeIdentifiers

struct FrontCardView: View {
    @ObservedObject var store: ScratchPadStore
    @ObservedObject var speech: SpeechManager

    @Binding var noteText: String
    @Binding var selectedTags: [String]
    @Binding var attachments: [DraftAttachment]

    var isFocused: Bool
    var onFlipToBack: () -> Void
    var onCollapse: () -> Void
    var onOpenSettings: () -> Void

    @State private var showTagPopover = false
    @State private var newTagInput = ""
    @State private var isDropTargeted = false
    @State private var showSentCheck = false
    @State private var attachmentError: String?

    private var totalAttachmentBytes: Int {
        attachments.reduce(0) { $0 + $1.sizeBytes }
    }

    private var canSend: Bool {
        let hasText = !noteText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        return (hasText || !attachments.isEmpty) && !store.isSending
    }

    var body: some View {
        ZStack(alignment: .topTrailing) {
            IndexCardPaperBackground(
                isBack: false,
                showRuledLines: true,
                headerHeight: AppConstants.cardHeaderHeight,
                lineSpacing: 24
            )

            VStack(spacing: 0) {
                headerBar
                    .frame(height: AppConstants.cardHeaderHeight)

                // Native scrollable & spellchecked ruled writing surface
                ZStack {
                    NoteTextView(
                        text: $noteText,
                        placeholder: "Jot a note, idea, or to-do… (⌘↩ to save)",
                        shouldFocus: isFocused && !store.isFlipped,
                        onSubmit: { triggerSend() },
                        onPasteAttachment: { draft in addAttachments([draft]) }
                    )
                    .padding(.horizontal, 16)
                    .padding(.top, 5)
                    .padding(.bottom, 4)

                    if isDropTargeted {
                        RoundedRectangle(cornerRadius: 8, style: .continuous)
                            .fill(Color(red: 0.16, green: 0.36, blue: 0.65).opacity(0.10))
                            .overlay(
                                RoundedRectangle(cornerRadius: 8, style: .continuous)
                                    .strokeBorder(
                                        Color(red: 0.16, green: 0.36, blue: 0.65).opacity(0.65),
                                        style: StrokeStyle(lineWidth: 1.5, dash: [6, 4])
                                    )
                            )
                            .overlay(
                                VStack(spacing: 4) {
                                    Image(systemName: "paperclip.badge.ellipsis")
                                        .font(.system(size: 20, weight: .semibold))
                                        .foregroundColor(Color(red: 0.16, green: 0.36, blue: 0.65))
                                    Text("Drop files to attach (20 MB max)")
                                        .font(.system(size: 12, weight: .semibold))
                                        .foregroundColor(Color(red: 0.16, green: 0.36, blue: 0.65))
                                }
                            )
                            .padding(10)
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)

                // Optional inline status / error bar
                if let banner = attachmentError ?? speech.statusError ?? store.statusBanner {
                    let isErr = (attachmentError != nil || speech.statusError != nil || store.isBannerError)
                    HStack(spacing: 6) {
                        Image(systemName: isErr ? "exclamationmark.triangle.fill" : "checkmark.circle.fill")
                            .font(.system(size: 10.5))
                        Text(banner)
                            .font(.system(size: 11, weight: .medium))
                            .lineLimit(1)
                        Spacer()
                        if attachmentError != nil || speech.statusError != nil {
                            Button {
                                attachmentError = nil
                                speech.statusError = nil
                            } label: {
                                Image(systemName: "xmark")
                                    .font(.system(size: 9, weight: .bold))
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .foregroundColor(isErr
                        ? Color(red: 0.68, green: 0.22, blue: 0.18)
                        : Color(red: 0.14, green: 0.44, blue: 0.25))
                    .padding(.horizontal, 14)
                    .padding(.vertical, 4)
                    .background(
                        (isErr
                            ? Color(red: 0.98, green: 0.90, blue: 0.88)
                            : Color(red: 0.88, green: 0.96, blue: 0.90))
                            .opacity(0.92)
                    )
                }

                // Attachments strip
                if !attachments.isEmpty {
                    attachmentsBar
                }

                Divider()
                    .background(Color(red: 0.78, green: 0.74, blue: 0.66).opacity(0.45))

                // Bottom bar: active tags aligned LEFT, tag dropdown + tools RIGHT
                bottomToolbar
                    .frame(height: 46)
            }

            // Interactive peeled top-right corner to flip to the Database
            CornerFoldButton(
                isBack: false,
                badgeCount: store.allDisplayNotes.count,
                action: onFlipToBack
            )
            .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        }
        .onDrop(of: [.fileURL, .image], isTargeted: $isDropTargeted) { providers in
            handleDrop(providers: providers)
        }
    }

    // MARK: - Header Bar (Natively draggable via CardWindow)

    private var headerBar: some View {
        HStack(spacing: 8) {
            HStack(spacing: 6) {
                Circle()
                    .fill(statusDotColor)
                    .frame(width: 7, height: 7)
                    .help(statusDotHelp)

                Text("SCRATCH PAD")
                    .font(.system(size: 11, weight: .bold, design: .monospaced))
                    .tracking(1.1)
                    .foregroundColor(Color(red: 0.34, green: 0.31, blue: 0.27))

                if speech.isListening {
                    HStack(spacing: 4) {
                        Circle()
                            .fill(Color.red)
                            .frame(width: 6, height: 6)
                        Text("Listening…")
                            .font(.system(size: 10.5, weight: .semibold))
                            .foregroundColor(Color(red: 0.76, green: 0.16, blue: 0.16))
                    }
                    .padding(.horizontal, 7)
                    .padding(.vertical, 2)
                    .background(Capsule().fill(Color.red.opacity(0.12)))
                } else if !store.pendingQueue.isEmpty {
                    Text("\(store.pendingQueue.count) queued")
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundColor(Color(red: 0.64, green: 0.38, blue: 0.06))
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(Capsule().fill(Color.orange.opacity(0.16)))
                }
            }

            Spacer()

            Button {
                store.togglePinMode()
            } label: {
                HStack(spacing: 3) {
                    Image(systemName: store.pinMode.iconName)
                        .font(.system(size: 10.5, weight: .semibold))
                    Text(store.pinMode.shortLabel)
                        .font(.system(size: 10.5, weight: .medium))
                }
                .foregroundColor(store.pinMode == .floating
                    ? Color(red: 0.16, green: 0.36, blue: 0.65)
                    : Color(red: 0.44, green: 0.42, blue: 0.38))
                .padding(.horizontal, 7)
                .padding(.vertical, 3.5)
                .background(
                    Capsule()
                        .fill(store.pinMode == .floating
                            ? Color(red: 0.16, green: 0.36, blue: 0.65).opacity(0.12)
                            : Color.black.opacity(0.04))
                )
            }
            .buttonStyle(.plain)
            .help("Toggle between Pinned to Desktop and Float on Top")

            Button(action: onOpenSettings) {
                Image(systemName: "gearshape")
                    .font(.system(size: 12, weight: .medium))
                    .foregroundColor(Color(red: 0.44, green: 0.42, blue: 0.38))
                    .frame(width: 24, height: 24)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .help("Settings & Google Sheets Connection (⌘,)")

            Button(action: onCollapse) {
                Image(systemName: "minus")
                    .font(.system(size: 12, weight: .bold))
                    .foregroundColor(Color(red: 0.44, green: 0.42, blue: 0.38))
                    .frame(width: 24, height: 24)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .help("Minimize to desktop card (⌘W)")

            Spacer().frame(width: 32)
        }
        .padding(.leading, 16)
        .padding(.trailing, 8)
    }

    // MARK: - Attachments Strip

    private var attachmentsBar: some View {
        HStack(spacing: 6) {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 6) {
                    ForEach(attachments) { item in
                        HStack(spacing: 4) {
                            Image(systemName: item.symbolName)
                                .font(.system(size: 10, weight: .semibold))
                                .foregroundColor(Color(red: 0.22, green: 0.36, blue: 0.56))
                            Text(item.name)
                                .font(.system(size: 10.5, weight: .medium))
                                .foregroundColor(Color(red: 0.18, green: 0.20, blue: 0.24))
                                .lineLimit(1)
                                .truncationMode(.middle)
                                .frame(maxWidth: 130)
                            Text(item.formattedSize)
                                .font(.system(size: 9.5))
                                .foregroundColor(.secondary)
                            Button {
                                withAnimation(.easeOut(duration: 0.15)) {
                                    attachments.removeAll { $0.id == item.id }
                                }
                            } label: {
                                Image(systemName: "xmark")
                                    .font(.system(size: 8.5, weight: .bold))
                                    .foregroundColor(.secondary)
                            }
                            .buttonStyle(.plain)
                        }
                        .padding(.horizontal, 8)
                        .padding(.vertical, 3.5)
                        .background(
                            RoundedRectangle(cornerRadius: 6, style: .continuous)
                                .fill(Color.white.opacity(0.85))
                        )
                        .overlay(
                            RoundedRectangle(cornerRadius: 6, style: .continuous)
                                .strokeBorder(Color(red: 0.72, green: 0.76, blue: 0.82), lineWidth: 0.75)
                        )
                    }
                }
                .padding(.vertical, 2)
            }

            let mbUsed = Double(totalAttachmentBytes) / (1024.0 * 1024.0)
            Text(String(format: "%.1f / 20 MB", mbUsed))
                .font(.system(size: 9.5, weight: .medium, design: .monospaced))
                .foregroundColor(mbUsed > 18 ? .red : .secondary)
                .fixedSize()
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 5)
        .background(Color(red: 0.96, green: 0.95, blue: 0.91).opacity(0.75))
    }

    // MARK: - Bottom Bar

    private var bottomToolbar: some View {
        HStack(spacing: 8) {
            // LEFT: Active tags move here as removable pills
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 5) {
                    if selectedTags.isEmpty {
                        Text("No tags")
                            .font(.system(size: 11))
                            .foregroundColor(Color(red: 0.54, green: 0.52, blue: 0.48).opacity(0.75))
                            .padding(.leading, 2)
                    } else {
                        ForEach(selectedTags, id: \.self) { tag in
                            TagPillView(tag: tag, onRemove: {
                                withAnimation(.spring(response: 0.22, dampingFraction: 0.8)) {
                                    selectedTags.removeAll { $0 == tag }
                                }
                            })
                            .transition(.scale(scale: 0.85).combined(with: .opacity))
                        }
                    }
                }
                .padding(.vertical, 4)
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            // Tag Dropdown Button + Popover
            Button {
                showTagPopover.toggle()
            } label: {
                HStack(spacing: 4) {
                    Image(systemName: "tag")
                        .font(.system(size: 11, weight: .semibold))
                    Text("Tags")
                        .font(.system(size: 11.5, weight: .medium))
                    Image(systemName: "chevron.down")
                        .font(.system(size: 8.5, weight: .bold))
                }
                .foregroundColor(Color(red: 0.24, green: 0.28, blue: 0.34))
                .padding(.horizontal, 9)
                .padding(.vertical, 5.5)
                .background(
                    RoundedRectangle(cornerRadius: 7, style: .continuous)
                        .fill(Color.white.opacity(0.88))
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 7, style: .continuous)
                        .strokeBorder(Color(red: 0.74, green: 0.71, blue: 0.64).opacity(0.85), lineWidth: 0.8)
                )
            }
            .buttonStyle(.plain)
            .popover(isPresented: $showTagPopover, arrowEdge: .bottom) {
                tagDropdownPopover
            }
            .help("Add or manage tags")

            // Paperclip Attachment Button
            Button {
                openFilePicker()
            } label: {
                Image(systemName: "paperclip")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundColor(attachments.isEmpty
                        ? Color(red: 0.34, green: 0.37, blue: 0.42)
                        : Color(red: 0.16, green: 0.36, blue: 0.65))
                    .frame(width: 28, height: 28)
                    .background(
                        RoundedRectangle(cornerRadius: 7, style: .continuous)
                            .fill(attachments.isEmpty ? Color.black.opacity(0.04) : Color(red: 0.16, green: 0.36, blue: 0.65).opacity(0.12))
                    )
            }
            .buttonStyle(.plain)
            .help("Attach files (up to 20 MB total) — or drag & drop / paste screenshot")

            // Native Dictation Mic Button
            Button {
                speech.toggle(currentText: noteText) { updated in
                    noteText = updated
                }
            } label: {
                ZStack {
                    if speech.isListening {
                        Circle()
                            .fill(Color.red.opacity(0.22 + Double(speech.audioLevel) * 0.35))
                            .frame(width: 28 + CGFloat(speech.audioLevel) * 6, height: 28 + CGFloat(speech.audioLevel) * 6)
                            .animation(.easeOut(duration: 0.08), value: speech.audioLevel)
                    }
                    Image(systemName: speech.isListening ? "mic.fill" : "mic")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundColor(speech.isListening
                            ? Color.white
                            : Color(red: 0.34, green: 0.37, blue: 0.42))
                        .frame(width: 28, height: 28)
                        .background(
                            RoundedRectangle(cornerRadius: 7, style: .continuous)
                                .fill(speech.isListening ? Color.red : Color.black.opacity(0.04))
                        )
                }
                .frame(width: 28, height: 28)
            }
            .buttonStyle(.plain)
            .help(speech.isListening ? "Stop dictation" : "Dictate note (native macOS speech-to-text)")

            // Send Button
            Button {
                triggerSend()
            } label: {
                HStack(spacing: 5) {
                    if store.isSending {
                        ProgressView()
                            .controlSize(.small)
                            .scaleEffect(0.75)
                            .colorScheme(.dark)
                    } else if showSentCheck {
                        Image(systemName: "checkmark")
                            .font(.system(size: 11.5, weight: .bold))
                    } else {
                        Image(systemName: "paperplane.fill")
                            .font(.system(size: 11, weight: .semibold))
                    }
                    Text(showSentCheck ? "Saved" : "Send")
                        .font(.system(size: 12, weight: .semibold))
                }
                .foregroundColor(.white)
                .padding(.horizontal, 12)
                .padding(.vertical, 6)
                .background(
                    RoundedRectangle(cornerRadius: 7, style: .continuous)
                        .fill(showSentCheck
                            ? Color(red: 0.18, green: 0.56, blue: 0.34)
                            : (canSend
                                ? Color(red: 0.16, green: 0.34, blue: 0.58)
                                : Color(red: 0.58, green: 0.62, blue: 0.68)))
                )
            }
            .buttonStyle(.plain)
            .disabled(!canSend)
            .help("Save note to Google Sheets (⌘↩)")
        }
        .padding(.horizontal, 14)
    }

    // MARK: - Tag Dropdown Popover

    private var tagDropdownPopover: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 6) {
                TextField("Add new tag…", text: $newTagInput)
                    .textFieldStyle(.roundedBorder)
                    .font(.system(size: 12))
                    .onSubmit { createAndSelectTag() }

                Button {
                    createAndSelectTag()
                } label: {
                    Image(systemName: "plus.circle.fill")
                        .font(.system(size: 17))
                        .foregroundColor(newTagInput.trimmingCharacters(in: .whitespaces).isEmpty
                            ? .secondary.opacity(0.4)
                            : Color(red: 0.16, green: 0.36, blue: 0.65))
                }
                .buttonStyle(.plain)
                .disabled(newTagInput.trimmingCharacters(in: .whitespaces).isEmpty)
            }

            Divider()

            if store.tags.isEmpty {
                Text("No saved tags yet. Type one above!")
                    .font(.system(size: 11.5))
                    .foregroundColor(.secondary)
                    .padding(.vertical, 6)
            } else {
                ScrollView {
                    VStack(spacing: 3) {
                        ForEach(store.tags, id: \.self) { tag in
                            let isSelected = selectedTags.contains { $0.caseInsensitiveCompare(tag) == .orderedSame }
                            HStack(spacing: 8) {
                                Button {
                                    toggleTag(tag)
                                } label: {
                                    HStack(spacing: 8) {
                                        Image(systemName: isSelected ? "checkmark.circle.fill" : "circle")
                                            .font(.system(size: 13))
                                            .foregroundColor(isSelected
                                                ? Color(red: 0.16, green: 0.36, blue: 0.65)
                                                : .secondary.opacity(0.55))

                                        TagPillView(tag: tag, compact: true)
                                        Spacer()
                                    }
                                    .contentShape(Rectangle())
                                }
                                .buttonStyle(.plain)

                                Button {
                                    selectedTags.removeAll { $0.caseInsensitiveCompare(tag) == .orderedSame }
                                    store.deleteTag(tag)
                                } label: {
                                    Image(systemName: "trash")
                                        .font(.system(size: 10.5))
                                        .foregroundColor(.secondary.opacity(0.65))
                                }
                                .buttonStyle(.plain)
                                .help("Delete tag \"\(tag)\" from saved list")
                            }
                            .padding(.horizontal, 6)
                            .padding(.vertical, 4)
                            .background(
                                RoundedRectangle(cornerRadius: 6)
                                    .fill(isSelected ? Color(red: 0.16, green: 0.36, blue: 0.65).opacity(0.08) : Color.clear)
                            )
                        }
                    }
                }
                .frame(maxHeight: 190)
            }
        }
        .padding(10)
        .frame(width: 230)
    }

    // MARK: - Actions

    private func toggleTag(_ tag: String) {
        withAnimation(.spring(response: 0.24, dampingFraction: 0.78)) {
            if let idx = selectedTags.firstIndex(where: { $0.caseInsensitiveCompare(tag) == .orderedSame }) {
                selectedTags.remove(at: idx)
            } else {
                selectedTags.append(tag)
            }
        }
    }

    private func createAndSelectTag() {
        guard let added = store.addTag(newTagInput) else { return }
        if !selectedTags.contains(where: { $0.caseInsensitiveCompare(added) == .orderedSame }) {
            withAnimation(.spring(response: 0.24, dampingFraction: 0.78)) {
                selectedTags.append(added)
            }
        }
        newTagInput = ""
    }

    private func openFilePicker() {
        let panel = NSOpenPanel()
        panel.allowsMultipleSelection = true
        panel.canChooseDirectories = false
        panel.canChooseFiles = true
        panel.title = "Attach Files (20 MB total cap)"
        panel.prompt = "Attach"

        if panel.runModal() == .OK {
            var drafts: [DraftAttachment] = []
            for url in panel.urls {
                if let draft = try? DraftAttachment.fromURL(url) {
                    drafts.append(draft)
                }
            }
            addAttachments(drafts)
        }
    }

    private func handleDrop(providers: [NSItemProvider]) -> Bool {
        var accepted = false
        for provider in providers {
            if provider.hasItemConformingToTypeIdentifier(UTType.fileURL.identifier) {
                accepted = true
                provider.loadItem(forTypeIdentifier: UTType.fileURL.identifier, options: nil) { item, _ in
                    var fileURL: URL?
                    if let data = item as? Data {
                        fileURL = URL(dataRepresentation: data, relativeTo: nil)
                    } else if let url = item as? URL {
                        fileURL = url
                    }
                    if let url = fileURL, let draft = try? DraftAttachment.fromURL(url) {
                        DispatchQueue.main.async {
                            addAttachments([draft])
                        }
                    }
                }
            } else if provider.hasItemConformingToTypeIdentifier(UTType.image.identifier) {
                accepted = true
                provider.loadDataRepresentation(forTypeIdentifier: UTType.image.identifier) { data, _ in
                    if let data {
                        let df = DateFormatter()
                        df.dateFormat = "HHmmss"
                        let draft = DraftAttachment(name: "Dropped_\(df.string(from: Date())).png", mimeType: "image/png", data: data)
                        DispatchQueue.main.async {
                            addAttachments([draft])
                        }
                    }
                }
            }
        }
        return accepted
    }

    private func addAttachments(_ incoming: [DraftAttachment]) {
        attachmentError = nil
        var runningTotal = totalAttachmentBytes
        var skippedNames: [String] = []

        for item in incoming {
            if runningTotal + item.sizeBytes > AppConstants.maxTotalAttachmentBytes {
                skippedNames.append(item.name)
                continue
            }
            runningTotal += item.sizeBytes
            withAnimation(.easeOut(duration: 0.16)) {
                attachments.append(item)
            }
        }

        if !skippedNames.isEmpty {
            attachmentError = "Skipped \(skippedNames.joined(separator: ", ")) — exceeds 20 MB total cap."
        }
    }

    private func triggerSend() {
        guard canSend else { return }
        if speech.isListening {
            speech.stop()
        }
        let textToSend = noteText
        let tagsToSend = selectedTags
        let filesToSend = attachments

        Task {
            let success = await store.sendNote(
                text: textToSend,
                selectedTags: tagsToSend,
                attachments: filesToSend
            )
            if success {
                noteText = ""
                selectedTags = []
                attachments = []
                attachmentError = nil
                withAnimation(.spring(response: 0.25, dampingFraction: 0.75)) {
                    showSentCheck = true
                }
                try? await Task.sleep(nanoseconds: 1_200_000_000)
                withAnimation(.easeOut(duration: 0.2)) {
                    showSentCheck = false
                }
            }
        }
    }

    private var statusDotColor: Color {
        if store.isSyncing || store.isSending { return Color.blue }
        if !store.isConfigured || !store.pendingQueue.isEmpty { return Color.orange }
        return Color(red: 0.20, green: 0.64, blue: 0.36)
    }

    private var statusDotHelp: String {
        if store.isSyncing || store.isSending { return "Syncing with Google Sheets…" }
        if !store.isConfigured { return "Local mode — open Settings to connect Google Sheets" }
        if !store.pendingQueue.isEmpty { return "\(store.pendingQueue.count) note(s) waiting to sync" }
        return "Connected to Google Sheets"
    }
}
