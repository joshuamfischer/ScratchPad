import AppKit
import SwiftUI
import UniformTypeIdentifiers

/// Real native NSScrollView + NSTextView aligned to the 3x5 index card's 24pt ruled lines.
/// - Smooth native macOS trackpad scrolling for long notes
/// - Native red-underline continuous spellchecking, grammar checking, and right-click corrections
/// - Cmd+Return submits the note; Cmd+V attaches copied screenshots or Finder files
struct NoteTextView: NSViewRepresentable {
    @Binding var text: String
    var placeholder: String = "Jot a note, idea, or to-do… (⌘↩ to save)"
    var shouldFocus: Bool = false
    var onSubmit: () -> Void
    var onPasteAttachment: (DraftAttachment) -> Void

    func makeCoordinator() -> Coordinator {
        Coordinator(self)
    }

    func makeNSView(context: Context) -> NSScrollView {
        let scrollView = NSScrollView()
        scrollView.drawsBackground = false
        scrollView.hasVerticalScroller = true
        scrollView.hasHorizontalScroller = false
        scrollView.autohidesScrollers = true
        scrollView.borderType = .noBorder
        scrollView.scrollerStyle = .overlay

        let textView = CardNSTextView(frame: NSRect(x: 0, y: 0, width: 480, height: 220))
        textView.delegate = context.coordinator
        textView.drawsBackground = false
        textView.backgroundColor = .clear
        textView.isRichText = false
        textView.isEditable = true
        textView.isSelectable = true
        textView.allowsUndo = true

        // Native macOS red-underline spellchecking & spelling corrections
        textView.isContinuousSpellCheckingEnabled = true
        textView.isAutomaticSpellingCorrectionEnabled = true
        textView.isGrammarCheckingEnabled = true
        textView.isAutomaticTextReplacementEnabled = true
        textView.isAutomaticQuoteSubstitutionEnabled = false
        textView.isAutomaticDashSubstitutionEnabled = false

        // Proper vertical scrolling geometry inside NSScrollView
        textView.minSize = NSSize(width: 0, height: 0)
        textView.maxSize = NSSize(width: CGFloat.greatestFiniteMagnitude, height: CGFloat.greatestFiniteMagnitude)
        textView.isVerticallyResizable = true
        textView.isHorizontallyResizable = false
        textView.autoresizingMask = [.width]
        textView.textContainer?.containerSize = NSSize(width: 480, height: CGFloat.greatestFiniteMagnitude)
        textView.textContainer?.widthTracksTextView = true
        textView.textContainer?.heightTracksTextView = false
        textView.textContainerInset = NSSize(width: 2, height: 4)
        textView.textContainer?.lineFragmentPadding = 2

        let paragraph = Self.lineParagraphStyle()
        let attrs: [NSAttributedString.Key: Any] = [
            .font: NSFont.systemFont(ofSize: 13.5, weight: .regular),
            .foregroundColor: NSColor(red: 0.14, green: 0.16, blue: 0.20, alpha: 1.0),
            .paragraphStyle: paragraph
        ]
        textView.defaultParagraphStyle = paragraph
        textView.typingAttributes = attrs
        textView.font = NSFont.systemFont(ofSize: 13.5, weight: .regular)
        textView.textColor = NSColor(red: 0.14, green: 0.16, blue: 0.20, alpha: 1.0)
        textView.insertionPointColor = NSColor(red: 0.16, green: 0.34, blue: 0.62, alpha: 1.0)

        textView.placeholderText = placeholder
        textView.onSubmit = onSubmit
        textView.onPasteAttachment = onPasteAttachment

        scrollView.documentView = textView
        context.coordinator.textView = textView

        return scrollView
    }

    func updateNSView(_ scrollView: NSScrollView, context: Context) {
        guard let textView = scrollView.documentView as? CardNSTextView else { return }
        context.coordinator.parent = self
        textView.onSubmit = onSubmit
        textView.onPasteAttachment = onPasteAttachment

        // Keep text container width synced with scroll view width
        let targetWidth = max(scrollView.contentSize.width - 4, 100)
        if let tc = textView.textContainer, abs(tc.containerSize.width - targetWidth) > 1 {
            tc.containerSize = NSSize(width: targetWidth, height: CGFloat.greatestFiniteMagnitude)
        }

        if textView.string != text {
            let selected = textView.selectedRange()
            textView.string = text
            applyLineHeight(to: textView)
            let safeLoc = min(selected.location, (text as NSString).length)
            textView.setSelectedRange(NSRange(location: safeLoc, length: 0))
            textView.needsDisplay = true
        }

        if shouldFocus, let window = textView.window, window.isKeyWindow, window.firstResponder !== textView {
            DispatchQueue.main.async {
                if window.isKeyWindow && window.firstResponder !== textView {
                    window.makeFirstResponder(textView)
                }
            }
        }
    }

    private func applyLineHeight(to textView: NSTextView) {
        let paragraph = Self.lineParagraphStyle()
        let attrs: [NSAttributedString.Key: Any] = [
            .font: NSFont.systemFont(ofSize: 13.5, weight: .regular),
            .foregroundColor: NSColor(red: 0.14, green: 0.16, blue: 0.20, alpha: 1.0),
            .paragraphStyle: paragraph
        ]
        textView.typingAttributes = attrs
        if let storage = textView.textStorage, storage.length > 0 {
            storage.addAttributes(attrs, range: NSRange(location: 0, length: storage.length))
        }
    }

    private static func lineParagraphStyle() -> NSMutableParagraphStyle {
        let paragraph = NSMutableParagraphStyle()
        paragraph.minimumLineHeight = 24
        paragraph.maximumLineHeight = 24
        return paragraph
    }

    final class Coordinator: NSObject, NSTextViewDelegate {
        var parent: NoteTextView
        weak var textView: CardNSTextView?

        init(_ parent: NoteTextView) {
            self.parent = parent
        }

        func textDidChange(_ notification: Notification) {
            guard let tv = notification.object as? NSTextView else { return }
            if parent.text != tv.string {
                parent.text = tv.string
            }
            tv.needsDisplay = true
        }
    }
}

final class CardNSTextView: NSTextView {
    var placeholderText: String = ""
    var onSubmit: (() -> Void)?
    var onPasteAttachment: ((DraftAttachment) -> Void)?

    override func draw(_ dirtyRect: NSRect) {
        super.draw(dirtyRect)
        if string.isEmpty && !placeholderText.isEmpty {
            let attrs: [NSAttributedString.Key: Any] = [
                .font: NSFont.systemFont(ofSize: 13.5, weight: .regular),
                .foregroundColor: NSColor(red: 0.52, green: 0.55, blue: 0.60, alpha: 0.72)
            ]
            let rect = NSRect(x: textContainerInset.width + 6, y: textContainerInset.height + 4, width: bounds.width - 16, height: 24)
            placeholderText.draw(in: rect, withAttributes: attrs)
        }
    }

    override func keyDown(with event: NSEvent) {
        // Cmd + Return submits the note
        if event.modifierFlags.contains(.command) && (event.keyCode == 36 || event.keyCode == 76) {
            onSubmit?()
            return
        }
        super.keyDown(with: event)
    }

    override func paste(_ sender: Any?) {
        let pb = NSPasteboard.general

        // 1. Copied Finder file URLs -> attach directly
        if let urls = pb.readObjects(forClasses: [NSURL.self], options: [.urlReadingFileURLsOnly: true]) as? [URL], !urls.isEmpty {
            var handled = false
            for url in urls {
                var isDir: ObjCBool = false
                if FileManager.default.fileExists(atPath: url.path, isDirectory: &isDir), !isDir.boolValue,
                   let draft = try? DraftAttachment.fromURL(url) {
                    onPasteAttachment?(draft)
                    handled = true
                }
            }
            if handled { return }
        }

        // 2. Copied image / screenshot (when no plain text takes precedence)
        let hasPlainText = (pb.string(forType: .string)?.isEmpty == false)
        if !hasPlainText {
            if let pngData = pb.data(forType: .png) {
                let name = "Screenshot_\(Self.stamp()).png"
                onPasteAttachment?(DraftAttachment(name: name, mimeType: "image/png", data: pngData))
                return
            }
            if let tiffData = pb.data(forType: .tiff),
               let rep = NSBitmapImageRep(data: tiffData),
               let pngData = rep.representation(using: .png, properties: [:]) {
                let name = "Screenshot_\(Self.stamp()).png"
                onPasteAttachment?(DraftAttachment(name: name, mimeType: "image/png", data: pngData))
                return
            }
        }

        super.paste(sender)
    }

    private static func stamp() -> String {
        let df = DateFormatter()
        df.dateFormat = "HHmmss"
        return df.string(from: Date())
    }
}
