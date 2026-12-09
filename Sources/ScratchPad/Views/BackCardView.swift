import AppKit
import SwiftUI

struct BackCardView: View {
    @ObservedObject var store: ScratchPadStore

    var onFlipToFront: () -> Void
    var onCollapse: () -> Void
    var onOpenSettings: () -> Void

    @State private var searchText: String = ""
    @State private var activeFilterTags: [String] = []
    @State private var showFilterTagPopover: Bool = false
    @State private var copiedNoteID: String? = nil

    /// Tokenizes search input by commas and whitespace; notes must match ALL terms (AND logic)
    /// AND must contain ALL selected filter tags (AND logic).
    private var filteredNotes: [NoteEntry] {
        let searchTerms = searchText
            .components(separatedBy: CharacterSet(charactersIn: ", ").union(.whitespacesAndNewlines))
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() }
            .filter { !$0.isEmpty }

        return store.allDisplayNotes.filter { entry in
            // 1. Multi-tag AND filter
            for requiredTag in activeFilterTags {
                let hasTag = entry.tags.contains { $0.caseInsensitiveCompare(requiredTag) == .orderedSame }
                if !hasTag { return false }
            }

            // 2. Multi-term AND search across note, tags, date, time, and attachment names
            guard !searchTerms.isEmpty else { return true }
            let searchableBlob = [
                entry.note,
                entry.date,
                entry.time,
                entry.tags.joined(separator: " "),
                entry.attachments.map(\.name).joined(separator: " ")
            ]
            .joined(separator: " ")
            .lowercased()

            return searchTerms.allSatisfy { searchableBlob.contains($0) }
        }
    }

    var body: some View {
        ZStack(alignment: .topTrailing) {
            IndexCardPaperBackground(
                isBack: true,
                showRuledLines: false,
                headerHeight: AppConstants.cardHeaderHeight,
                lineSpacing: 24
            )

            VStack(spacing: 0) {
                headerBar
                    .frame(height: AppConstants.cardHeaderHeight)

                // Multi-term search + Multi-tag filter bar (matching front tag picker UX)
                VStack(spacing: 6) {
                    searchRow
                    tagFilterRow
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 7)

                // Connection hint banner if Google Apps Script URL isn't configured yet
                if !store.isConfigured {
                    HStack(spacing: 8) {
                        Image(systemName: "link.badge.plus")
                            .font(.system(size: 11.5, weight: .semibold))
                            .foregroundColor(Color(red: 0.16, green: 0.36, blue: 0.65))
                        Text("Local mode — connect your Google Sheet to sync across devices.")
                            .font(.system(size: 11))
                            .foregroundColor(Color(red: 0.24, green: 0.28, blue: 0.34))
                        Spacer()
                        Button("Connect…") {
                            onOpenSettings()
                        }
                        .font(.system(size: 11, weight: .semibold))
                        .buttonStyle(.bordered)
                        .controlSize(.mini)
                    }
                    .padding(.horizontal, 12)
                    .padding(.vertical, 6)
                    .background(Color(red: 0.89, green: 0.93, blue: 0.98).opacity(0.85))
                }

                Divider()
                    .background(Color(red: 0.78, green: 0.74, blue: 0.66).opacity(0.45))

                if filteredNotes.isEmpty {
                    emptyState
                } else {
                    ScrollView {
                        LazyVStack(spacing: 7) {
                            ForEach(filteredNotes) { entry in
                                noteRowCard(entry)
                            }
                        }
                        .padding(.horizontal, 14)
                        .padding(.vertical, 10)
                    }
                }
            }

            // Single clean top-right peeled corner to flip back to Front (zero stray blue corner)
            CornerFoldButton(
                isBack: true,
                badgeCount: store.allDisplayNotes.count,
                action: onFlipToFront
            )
            .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        }
    }

    // MARK: - Header Bar (Natively draggable via CardWindow)

    private var headerBar: some View {
        HStack(spacing: 8) {
            HStack(spacing: 6) {
                Image(systemName: "tablecells")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundColor(Color(red: 0.22, green: 0.40, blue: 0.60))

                Text("NOTES DATABASE")
                    .font(.system(size: 11, weight: .bold, design: .monospaced))
                    .tracking(1.0)
                    .foregroundColor(Color(red: 0.26, green: 0.31, blue: 0.37))

                Text("\(filteredNotes.count)")
                    .font(.system(size: 10, weight: .bold, design: .rounded))
                    .foregroundColor(Color(red: 0.22, green: 0.40, blue: 0.60))
                    .padding(.horizontal, 6)
                    .padding(.vertical, 1.5)
                    .background(Capsule().fill(Color(red: 0.22, green: 0.40, blue: 0.60).opacity(0.13)))
            }

            Spacer()

            Button {
                Task { await store.syncAll() }
            } label: {
                if store.isSyncing {
                    ProgressView()
                        .controlSize(.small)
                        .scaleEffect(0.65)
                        .frame(width: 24, height: 24)
                } else {
                    Image(systemName: "arrow.clockwise")
                        .font(.system(size: 11.5, weight: .semibold))
                        .foregroundColor(Color(red: 0.34, green: 0.38, blue: 0.44))
                        .frame(width: 24, height: 24)
                }
            }
            .buttonStyle(.plain)
            .disabled(!store.isConfigured || store.isSyncing)
            .help(store.isConfigured ? "Sync latest notes from Google Sheets" : "Connect Google Sheet in Settings to sync")

            Button {
                if let url = URL(string: store.effectiveSheetURL) {
                    NSWorkspace.shared.open(url)
                }
            } label: {
                Image(systemName: "arrow.up.right.square")
                    .font(.system(size: 12, weight: .medium))
                    .foregroundColor(Color(red: 0.34, green: 0.38, blue: 0.44))
                    .frame(width: 24, height: 24)
            }
            .buttonStyle(.plain)
            .help(store.sheetURL.isEmpty ? "Create a new Google Sheet" : "Open connected Google Sheet in browser")

            Button(action: onCollapse) {
                Image(systemName: "minus")
                    .font(.system(size: 12, weight: .bold))
                    .foregroundColor(Color(red: 0.44, green: 0.42, blue: 0.38))
                    .frame(width: 24, height: 24)
            }
            .buttonStyle(.plain)
            .help("Minimize to desktop card (⌘W)")

            Spacer().frame(width: 32)
        }
        .padding(.leading, 16)
        .padding(.trailing, 8)
    }

    // MARK: - Multi-Term Search Row

    private var searchRow: some View {
        HStack(spacing: 6) {
            Image(systemName: "magnifyingglass")
                .font(.system(size: 11))
                .foregroundColor(.secondary)
            TextField("Search multiple terms (spaces or commas match all)…", text: $searchText)
                .textFieldStyle(.plain)
                .font(.system(size: 12))
            if !searchText.isEmpty {
                Button {
                    searchText = ""
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .font(.system(size: 11))
                        .foregroundColor(.secondary.opacity(0.7))
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 5)
        .background(
            RoundedRectangle(cornerRadius: 7, style: .continuous)
                .fill(Color.white.opacity(0.88))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 7, style: .continuous)
                .strokeBorder(Color(red: 0.76, green: 0.73, blue: 0.67).opacity(0.75), lineWidth: 0.8)
        )
    }

    // MARK: - Multi-Tag Filter Row (Added tags move LEFT, matching Front card)

    private var tagFilterRow: some View {
        HStack(spacing: 8) {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 5) {
                    if activeFilterTags.isEmpty {
                        Text("All tags (add tags to narrow results)")
                            .font(.system(size: 10.5))
                            .foregroundColor(Color(red: 0.50, green: 0.49, blue: 0.46).opacity(0.82))
                            .padding(.leading, 2)
                    } else {
                        ForEach(activeFilterTags, id: \.self) { tag in
                            TagPillView(tag: tag, onRemove: {
                                withAnimation(.spring(response: 0.22, dampingFraction: 0.8)) {
                                    activeFilterTags.removeAll { $0.caseInsensitiveCompare(tag) == .orderedSame }
                                }
                            }, compact: true)
                            .transition(.scale(scale: 0.85).combined(with: .opacity))
                        }

                        if activeFilterTags.count > 1 {
                            Button("Clear") {
                                withAnimation(.easeOut(duration: 0.15)) {
                                    activeFilterTags.removeAll()
                                }
                            }
                            .font(.system(size: 10, weight: .medium))
                            .foregroundColor(.secondary)
                            .buttonStyle(.plain)
                            .padding(.leading, 2)
                        }
                    }
                }
                .padding(.vertical, 2)
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            // Multi-Tag Filter Dropdown Button (matches Front Tag dropdown!)
            Button {
                showFilterTagPopover.toggle()
            } label: {
                HStack(spacing: 4) {
                    Image(systemName: "tag")
                        .font(.system(size: 10.5, weight: .semibold))
                    Text(activeFilterTags.isEmpty ? "Filter Tags" : "Tags (\(activeFilterTags.count))")
                        .font(.system(size: 11, weight: .medium))
                    Image(systemName: "chevron.down")
                        .font(.system(size: 8, weight: .bold))
                }
                .foregroundColor(activeFilterTags.isEmpty
                    ? Color(red: 0.26, green: 0.30, blue: 0.36)
                    : Color(red: 0.16, green: 0.36, blue: 0.65))
                .padding(.horizontal, 8)
                .padding(.vertical, 4)
                .background(
                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                        .fill(activeFilterTags.isEmpty
                            ? Color.white.opacity(0.88)
                            : Color(red: 0.89, green: 0.93, blue: 0.98))
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                        .strokeBorder(Color(red: 0.74, green: 0.71, blue: 0.64).opacity(0.85), lineWidth: 0.8)
                )
            }
            .buttonStyle(.plain)
            .popover(isPresented: $showFilterTagPopover, arrowEdge: .bottom) {
                filterTagPopover
            }
            .help("Filter database by one or more tags (notes must include all selected tags)")
        }
    }

    private var filterTagPopover: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text("Filter by Tags (Match All)")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundColor(.secondary)
                Spacer()
                if !activeFilterTags.isEmpty {
                    Button("Clear All") {
                        activeFilterTags.removeAll()
                    }
                    .font(.system(size: 10.5, weight: .medium))
                    .buttonStyle(.plain)
                    .foregroundColor(Color(red: 0.16, green: 0.36, blue: 0.65))
                }
            }

            Divider()

            if store.tags.isEmpty {
                Text("No saved tags yet.")
                    .font(.system(size: 11.5))
                    .foregroundColor(.secondary)
                    .padding(.vertical, 6)
            } else {
                ScrollView {
                    VStack(spacing: 3) {
                        ForEach(store.tags, id: \.self) { tag in
                            let isSelected = activeFilterTags.contains { $0.caseInsensitiveCompare(tag) == .orderedSame }
                            Button {
                                toggleFilterTag(tag)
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
                                .padding(.horizontal, 6)
                                .padding(.vertical, 4)
                                .background(
                                    RoundedRectangle(cornerRadius: 6)
                                        .fill(isSelected ? Color(red: 0.16, green: 0.36, blue: 0.65).opacity(0.08) : Color.clear)
                                )
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
                .frame(maxHeight: 190)
            }
        }
        .padding(10)
        .frame(width: 220)
    }

    private func toggleFilterTag(_ tag: String) {
        withAnimation(.spring(response: 0.22, dampingFraction: 0.8)) {
            if let idx = activeFilterTags.firstIndex(where: { $0.caseInsensitiveCompare(tag) == .orderedSame }) {
                activeFilterTags.remove(at: idx)
            } else {
                activeFilterTags.append(tag)
            }
        }
    }

    // MARK: - Note Row Card

    private func noteRowCard(_ entry: NoteEntry) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            HStack(spacing: 6) {
                Text("\(entry.date) • \(entry.time)")
                    .font(.system(size: 10, weight: .medium, design: .monospaced))
                    .foregroundColor(Color(red: 0.44, green: 0.46, blue: 0.50))

                if entry.isPending == true {
                    Text(store.isConfigured ? "Queued" : "Local")
                        .font(.system(size: 9.5, weight: .semibold))
                        .foregroundColor(Color(red: 0.65, green: 0.38, blue: 0.05))
                        .padding(.horizontal, 5)
                        .padding(.vertical, 1)
                        .background(Capsule().fill(Color.orange.opacity(0.18)))
                }

                Spacer()

                Button {
                    NSPasteboard.general.clearContents()
                    NSPasteboard.general.setString(entry.note, forType: .string)
                    copiedNoteID = entry.id
                    Task {
                        try? await Task.sleep(nanoseconds: 1_200_000_000)
                        if copiedNoteID == entry.id { copiedNoteID = nil }
                    }
                } label: {
                    HStack(spacing: 3) {
                        Image(systemName: copiedNoteID == entry.id ? "checkmark" : "doc.on.doc")
                            .font(.system(size: 9.5, weight: .semibold))
                        if copiedNoteID == entry.id {
                            Text("Copied")
                                .font(.system(size: 9.5, weight: .medium))
                        }
                    }
                    .foregroundColor(copiedNoteID == entry.id
                        ? Color(red: 0.14, green: 0.50, blue: 0.28)
                        : Color.secondary.opacity(0.75))
                }
                .buttonStyle(.plain)
                .help("Copy note text")
            }

            if !entry.note.isEmpty {
                Text(entry.note)
                    .font(.system(size: 12.5))
                    .foregroundColor(Color(red: 0.14, green: 0.16, blue: 0.20))
                    .fixedSize(horizontal: false, vertical: true)
                    .textSelection(.enabled)
            }

            if !entry.tags.isEmpty || !entry.attachments.isEmpty {
                HStack(spacing: 5) {
                    ForEach(entry.tags, id: \.self) { tag in
                        TagPillView(tag: tag, onTap: {
                            toggleFilterTag(tag)
                        }, compact: true)
                    }

                    ForEach(entry.attachments) { att in
                        if let url = URL(string: att.url), !att.url.isEmpty {
                            Button {
                                NSWorkspace.shared.open(url)
                            } label: {
                                HStack(spacing: 3) {
                                    Image(systemName: "paperclip")
                                        .font(.system(size: 9, weight: .semibold))
                                    Text(att.name)
                                        .font(.system(size: 10, weight: .medium))
                                        .lineLimit(1)
                                        .truncationMode(.middle)
                                        .frame(maxWidth: 120)
                                }
                                .foregroundColor(Color(red: 0.15, green: 0.36, blue: 0.66))
                                .padding(.horizontal, 6)
                                .padding(.vertical, 2)
                                .background(
                                    RoundedRectangle(cornerRadius: 5, style: .continuous)
                                        .fill(Color(red: 0.90, green: 0.94, blue: 0.99))
                                )
                            }
                            .buttonStyle(.plain)
                            .help("Open attachment in Google Drive")
                        } else {
                            HStack(spacing: 3) {
                                Image(systemName: "paperclip")
                                    .font(.system(size: 9))
                                Text(att.name)
                                    .font(.system(size: 10))
                                    .lineLimit(1)
                            }
                            .foregroundColor(.secondary)
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2)
                            .background(
                                RoundedRectangle(cornerRadius: 5, style: .continuous)
                                    .fill(Color.black.opacity(0.05))
                            )
                        }
                    }
                }
            }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 8)
        .background(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .fill(Color.white.opacity(0.86))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .strokeBorder(Color(red: 0.78, green: 0.75, blue: 0.68).opacity(0.55), lineWidth: 0.75)
        )
    }

    private var emptyState: some View {
        VStack(spacing: 8) {
            Spacer()
            Image(systemName: searchText.isEmpty && activeFilterTags.isEmpty ? "note.text" : "magnifyingglass")
                .font(.system(size: 24, weight: .light))
                .foregroundColor(Color(red: 0.56, green: 0.54, blue: 0.50))
            Text(searchText.isEmpty && activeFilterTags.isEmpty
                ? "No notes yet — flip the card to jot your first one!"
                : "No notes match all of your search terms and selected tags.")
                .font(.system(size: 12))
                .foregroundColor(.secondary)
            if !searchText.isEmpty || !activeFilterTags.isEmpty {
                Button("Clear Filters") {
                    searchText = ""
                    activeFilterTags.removeAll()
                }
                .buttonStyle(.bordered)
                .controlSize(.small)
            } else {
                Button("Flip to Front") { onFlipToFront() }
                    .buttonStyle(.bordered)
                    .controlSize(.small)
            }
            Spacer()
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}
