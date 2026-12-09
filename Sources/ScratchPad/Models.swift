import Foundation
import SwiftUI
import UniformTypeIdentifiers

// MARK: - Constants

enum AppConstants {
    static let maxTotalAttachmentBytes: Int = 20 * 1024 * 1024 // 20 MB total cap
    static let newSheetURL = "https://sheets.new"
    static let defaultTags = ["Idea", "To-Do", "Work", "Personal", "Follow-Up"]
    static let collapsedSize = CGSize(width: 96, height: 68)
    static let expandedSize = CGSize(width: 560, height: 374)
    static let cardHeaderHeight: CGFloat = 44
}

// MARK: - Models

struct AttachmentLink: Codable, Identifiable, Hashable {
    var id: String { url + "::" + name }
    let name: String
    let url: String
}

struct NoteEntry: Codable, Identifiable, Hashable {
    let id: String
    let rowNumber: Int?
    let date: String
    let time: String
    let note: String
    let tags: [String]
    let attachments: [AttachmentLink]
    var isPending: Bool?
}

struct DraftAttachment: Identifiable, Hashable {
    let id: UUID
    let name: String
    let mimeType: String
    let data: Data

    init(id: UUID = UUID(), name: String, mimeType: String, data: Data) {
        self.id = id
        self.name = name
        self.mimeType = mimeType
        self.data = data
    }

    var sizeBytes: Int { data.count }

    var formattedSize: String {
        ByteCountFormatter.string(fromByteCount: Int64(sizeBytes), countStyle: .file)
    }

    var symbolName: String {
        let lower = mimeType.lowercased()
        if lower.hasPrefix("image/") { return "photo" }
        if lower == "application/pdf" { return "doc.richtext" }
        if lower.hasPrefix("audio/") { return "waveform" }
        if lower.hasPrefix("video/") { return "film" }
        if lower.contains("spreadsheet") || name.lowercased().hasSuffix(".csv") || name.lowercased().hasSuffix(".xlsx") {
            return "tablecells"
        }
        return "doc.fill"
    }

    static func fromURL(_ url: URL) throws -> DraftAttachment {
        let data = try Data(contentsOf: url)
        let name = url.lastPathComponent
        let mimeType: String
        if let utType = UTType(filenameExtension: url.pathExtension),
           let preferred = utType.preferredMIMEType {
            mimeType = preferred
        } else {
            mimeType = "application/octet-stream"
        }
        return DraftAttachment(name: name, mimeType: mimeType, data: data)
    }
}

struct PendingAttachmentPayload: Codable {
    let name: String
    let mimeType: String
    let base64: String
}

struct PendingNotePayload: Codable, Identifiable {
    let id: String
    let date: String
    let time: String
    let note: String
    let tags: [String]
    let attachments: [PendingAttachmentPayload]
    let createdAt: Date
}

// MARK: - Window & Hotkey Preferences

enum WindowPinMode: String, CaseIterable, Identifiable {
    case desktop
    case floating

    var id: String { rawValue }

    var label: String {
        switch self {
        case .desktop: return "Pinned to Desktop"
        case .floating: return "Float on Top"
        }
    }

    var shortLabel: String {
        switch self {
        case .desktop: return "Desktop"
        case .floating: return "On Top"
        }
    }

    var iconName: String {
        switch self {
        case .desktop: return "macwindow.on.rectangle"
        case .floating: return "pin.fill"
        }
    }
}

enum HotkeyPreset: String, CaseIterable, Identifiable {
    case ctrlOptSpace
    case ctrlOptN
    case cmdOptN
    case ctrlShiftSpace

    var id: String { rawValue }

    var displayLabel: String {
        switch self {
        case .ctrlOptSpace: return "⌃⌥Space"
        case .ctrlOptN: return "⌃⌥N"
        case .cmdOptN: return "⌘⌥N"
        case .ctrlShiftSpace: return "⌃⇧Space"
        }
    }

    var description: String {
        switch self {
        case .ctrlOptSpace: return "Control + Option + Space (Default)"
        case .ctrlOptN: return "Control + Option + N"
        case .cmdOptN: return "Command + Option + N"
        case .ctrlShiftSpace: return "Control + Shift + Space"
        }
    }
}

// MARK: - Archival Tag Color Palette

enum TagPalette {
    struct Swatch {
        let background: Color
        let border: Color
        let text: Color
    }

    private static let swatches: [Swatch] = [
        Swatch(
            background: Color(red: 0.89, green: 0.93, blue: 0.98),
            border: Color(red: 0.67, green: 0.78, blue: 0.91),
            text: Color(red: 0.16, green: 0.30, blue: 0.49)
        ),
        Swatch(
            background: Color(red: 0.89, green: 0.95, blue: 0.90),
            border: Color(red: 0.67, green: 0.82, blue: 0.69),
            text: Color(red: 0.17, green: 0.40, blue: 0.22)
        ),
        Swatch(
            background: Color(red: 0.99, green: 0.94, blue: 0.84),
            border: Color(red: 0.90, green: 0.77, blue: 0.54),
            text: Color(red: 0.52, green: 0.34, blue: 0.08)
        ),
        Swatch(
            background: Color(red: 0.98, green: 0.90, blue: 0.89),
            border: Color(red: 0.89, green: 0.69, blue: 0.66),
            text: Color(red: 0.55, green: 0.20, blue: 0.18)
        ),
        Swatch(
            background: Color(red: 0.94, green: 0.90, blue: 0.97),
            border: Color(red: 0.78, green: 0.69, blue: 0.87),
            text: Color(red: 0.37, green: 0.21, blue: 0.51)
        ),
        Swatch(
            background: Color(red: 0.87, green: 0.95, blue: 0.95),
            border: Color(red: 0.62, green: 0.82, blue: 0.82),
            text: Color(red: 0.12, green: 0.40, blue: 0.42)
        )
    ]

    static func swatch(for tag: String) -> Swatch {
        var hash: UInt64 = 5381
        for byte in tag.lowercased().utf8 {
            hash = ((hash << 5) &+ hash) &+ UInt64(byte)
        }
        return swatches[Int(hash % UInt64(swatches.count))]
    }
}
