import AppKit
import SwiftUI

@main
struct ScratchPadMain {
    static func main() {
        let app = NSApplication.shared
        let delegate = AppDelegate()
        app.delegate = delegate
        app.run()
    }
}

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    private let store = ScratchPadStore()
    private let hotkeyManager = HotkeyManager()

    private var statusItem: NSStatusItem?
    private var cardWindow: CardWindow?
    private var settingsWindow: NSWindow?

    // Top-left anchor persistence (left-to-right expand & collapse)
    private let anchorLeftKey = "scratchpad.anchorLeft"
    private let anchorTopKey = "scratchpad.anchorTop"

    func applicationDidFinishLaunching(_ notification: Notification) {
        // Full App mode: appears in Dock, Cmd+Tab, and Mission Control ("Show All Open Windows")
        NSApp.setActivationPolicy(.regular)

        setupMainMenu()
        setupStatusItem()
        setupCardWindow()
        wireStoreCallbacks()

        hotkeyManager.register(preset: store.hotkeyPreset) { [weak self] in
            Task { @MainActor in
                self?.toggleFromHotkey()
            }
        }
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        if !store.isExpanded {
            store.setExpanded(true, flipToBack: false)
        } else {
            focusCardWindow()
        }
        return true
    }

    // MARK: - Full macOS Application Menu Bar

    private func setupMainMenu() {
        let mainMenu = NSMenu()

        // App Menu
        let appMenuItem = NSMenuItem()
        let appMenu = NSMenu(title: "ScratchPad")
        appMenu.addItem(withTitle: "About ScratchPad", action: #selector(NSApplication.orderFrontStandardAboutPanel(_:)), keyEquivalent: "")
        appMenu.addItem(.separator())
        let settingsMenuItem = NSMenuItem(title: "Settings…", action: #selector(menuOpenSettings), keyEquivalent: ",")
        settingsMenuItem.target = self
        appMenu.addItem(settingsMenuItem)
        appMenu.addItem(.separator())
        appMenu.addItem(withTitle: "Hide ScratchPad", action: #selector(NSApplication.hide(_:)), keyEquivalent: "h")
        appMenu.addItem(withTitle: "Quit ScratchPad", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        appMenuItem.submenu = appMenu
        mainMenu.addItem(appMenuItem)

        // File Menu
        let fileMenuItem = NSMenuItem()
        let fileMenu = NSMenu(title: "File")
        let newNoteItem = NSMenuItem(title: "New Note", action: #selector(menuOpenFront), keyEquivalent: "n")
        newNoteItem.target = self
        fileMenu.addItem(newNoteItem)
        let dbItem = NSMenuItem(title: "Flip to Notes Database", action: #selector(menuOpenDatabase), keyEquivalent: "d")
        dbItem.target = self
        fileMenu.addItem(dbItem)
        fileMenu.addItem(.separator())
        let closeItem = NSMenuItem(title: "Minimize to Desktop Card", action: #selector(menuCollapseCard), keyEquivalent: "w")
        closeItem.target = self
        fileMenu.addItem(closeItem)
        fileMenuItem.submenu = fileMenu
        mainMenu.addItem(fileMenuItem)

        // Edit Menu (enables Cmd+C/V/X/A/Z and macOS Spelling & Grammar menus)
        let editMenuItem = NSMenuItem()
        let editMenu = NSMenu(title: "Edit")
        editMenu.addItem(withTitle: "Undo", action: Selector(("undo:")), keyEquivalent: "z")
        editMenu.addItem(withTitle: "Redo", action: Selector(("redo:")), keyEquivalent: "Z")
        editMenu.addItem(.separator())
        editMenu.addItem(withTitle: "Cut", action: #selector(NSText.cut(_:)), keyEquivalent: "x")
        editMenu.addItem(withTitle: "Copy", action: #selector(NSText.copy(_:)), keyEquivalent: "c")
        editMenu.addItem(withTitle: "Paste", action: #selector(NSText.paste(_:)), keyEquivalent: "v")
        editMenu.addItem(withTitle: "Select All", action: #selector(NSText.selectAll(_:)), keyEquivalent: "a")
        editMenuItem.submenu = editMenu
        mainMenu.addItem(editMenuItem)

        NSApp.mainMenu = mainMenu
    }

    // MARK: - Custom Notecard Menu Bar Icon

    private func setupStatusItem() {
        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        if let button = item.button {
            button.image = Self.makeNotecardStatusIcon()
            button.imagePosition = .imageOnly
            button.action = #selector(statusItemClicked(_:))
            button.target = self
            button.sendAction(on: [.leftMouseUp, .rightMouseUp])
            button.toolTip = "ScratchPad (\(store.hotkeyPreset.displayLabel))"
        }
        statusItem = item
    }

    /// Hand-drawn crisp vector 3x5 index card template icon (landscape card outline,
    /// thin header line — no solid filled Calendar-style top bar — plus ruled lines).
    private static func makeNotecardStatusIcon() -> NSImage {
        let size = NSSize(width: 19, height: 14)
        let image = NSImage(size: size, flipped: false) { rect in
            NSColor.black.setStroke()

            // Landscape 3x5 notecard border
            let cardRect = NSRect(x: 1.0, y: 1.25, width: 17.0, height: 11.5)
            let border = NSBezierPath(roundedRect: cardRect, xRadius: 2.2, yRadius: 2.2)
            border.lineWidth = 1.25
            border.stroke()

            // Thin header rule (no solid filled bar!)
            let topRule = NSBezierPath()
            topRule.move(to: NSPoint(x: 1.5, y: 9.2))
            topRule.line(to: NSPoint(x: 17.5, y: 9.2))
            topRule.lineWidth = 0.9
            topRule.stroke()

            // Two delicate ruled horizontal lines
            for y in [6.3, 3.7] {
                let line = NSBezierPath()
                line.move(to: NSPoint(x: 3.4, y: y))
                line.line(to: NSPoint(x: 15.6, y: y))
                line.lineWidth = 0.75
                line.stroke()
            }
            return true
        }
        image.isTemplate = true
        return image
    }

    @objc private func statusItemClicked(_ sender: NSStatusBarButton) {
        showStatusMenu()
    }

    private func showStatusMenu() {
        let menu = NSMenu()

        let openItem = NSMenuItem(
            title: store.isExpanded ? "Minimize ScratchPad" : "Open ScratchPad (\(store.hotkeyPreset.displayLabel))",
            action: #selector(menuToggleExpand),
            keyEquivalent: ""
        )
        openItem.target = self
        menu.addItem(openItem)

        let dbItem = NSMenuItem(title: "View Notes Database (Flip Card)", action: #selector(menuOpenDatabase), keyEquivalent: "")
        dbItem.target = self
        menu.addItem(dbItem)

        menu.addItem(.separator())

        let pinItem = NSMenuItem(
            title: store.pinMode == .floating ? "✓ Float on Top of Windows" : "Float on Top of Windows",
            action: #selector(menuTogglePinMode),
            keyEquivalent: ""
        )
        pinItem.target = self
        menu.addItem(pinItem)

        let iconItem = NSMenuItem(
            title: store.showDesktopIcon ? "✓ Show Desktop Card Icon" : "Show Desktop Card Icon",
            action: #selector(menuToggleDesktopIcon),
            keyEquivalent: ""
        )
        iconItem.target = self
        menu.addItem(iconItem)

        menu.addItem(.separator())

        let syncItem = NSMenuItem(title: "Sync Now with Google Sheets", action: #selector(menuSyncNow), keyEquivalent: "")
        syncItem.target = self
        syncItem.isEnabled = store.isConfigured
        menu.addItem(syncItem)

        let sheetItem = NSMenuItem(
            title: store.sheetURL.isEmpty ? "Create Google Sheet…" : "Open Google Sheet in Browser",
            action: #selector(menuOpenSheet),
            keyEquivalent: ""
        )
        sheetItem.target = self
        menu.addItem(sheetItem)

        menu.addItem(.separator())

        let settingsItem = NSMenuItem(title: "Settings…", action: #selector(menuOpenSettings), keyEquivalent: ",")
        settingsItem.target = self
        menu.addItem(settingsItem)

        let quitItem = NSMenuItem(title: "Quit ScratchPad", action: #selector(menuQuit), keyEquivalent: "q")
        quitItem.target = self
        menu.addItem(quitItem)

        statusItem?.menu = menu
        statusItem?.button?.performClick(nil)
        statusItem?.menu = nil
    }

    @objc private func menuToggleExpand() { store.toggleExpanded() }
    @objc private func menuOpenFront() { store.setExpanded(true, flipToBack: false) }
    @objc private func menuOpenDatabase() { store.setExpanded(true, flipToBack: true) }
    @objc private func menuCollapseCard() { store.setExpanded(false) }
    @objc private func menuTogglePinMode() { store.togglePinMode() }
    @objc private func menuToggleDesktopIcon() { store.showDesktopIcon.toggle() }
    @objc private func menuSyncNow() { Task { await store.syncAll() } }
    @objc private func menuOpenSheet() {
        if let url = URL(string: store.effectiveSheetURL) { NSWorkspace.shared.open(url) }
    }
    @objc private func menuOpenSettings() { openSettingsWindow() }
    @objc private func menuQuit() { NSApp.terminate(nil) }

    // MARK: - Native Full-App Borderless 3x5 Card Window

    private func setupCardWindow() {
        let initialSize = AppConstants.collapsedSize
        let origin = savedOrigin(for: initialSize)
        let rect = NSRect(origin: origin, size: initialSize)

        let window = CardWindow(
            contentRect: rect,
            styleMask: [.borderless],
            backing: .buffered,
            defer: false
        )
        window.title = "ScratchPad"
        window.isOpaque = false
        window.backgroundColor = .clear
        window.hasShadow = false
        window.isMovableByWindowBackground = false
        window.hidesOnDeactivate = false
        // Managed by Mission Control ("Show All Open Windows") & visible across Spaces
        window.collectionBehavior = [.canJoinAllSpaces, .managed]

        window.isExpandedProvider = { [weak self] in
            self?.store.isExpanded ?? false
        }
        window.onCollapsedClick = { [weak self] in
            self?.store.setExpanded(true, flipToBack: false)
        }
        window.onDragEnded = { [weak self] in
            self?.persistTopLeftAnchor()
        }

        let rootView = IndexCardContainerView(
            store: store,
            onOpenSettings: { [weak self] in self?.openSettingsWindow() }
        )
        let hosting = NSHostingView(rootView: rootView)
        hosting.wantsLayer = true
        hosting.layer?.backgroundColor = NSColor.clear.cgColor
        window.contentView = hosting

        self.cardWindow = window
        applyWindowLevel(for: store.pinMode, expanded: store.isExpanded)

        if store.showDesktopIcon {
            window.orderFront(nil)
        }
    }

    private func wireStoreCallbacks() {
        store.onPinModeChanged = { [weak self] mode in
            guard let self else { return }
            self.applyWindowLevel(for: mode, expanded: self.store.isExpanded)
        }

        store.onHotkeyChanged = { [weak self] preset in
            guard let self else { return }
            self.statusItem?.button?.toolTip = "ScratchPad (\(preset.displayLabel))"
            self.hotkeyManager.register(preset: preset) { [weak self] in
                Task { @MainActor in
                    self?.toggleFromHotkey()
                }
            }
        }

        store.onShowDesktopIconChanged = { [weak self] visible in
            guard let self, let window = self.cardWindow else { return }
            if !self.store.isExpanded {
                if visible {
                    window.orderFront(nil)
                } else {
                    window.orderOut(nil)
                }
            }
        }

        store.onExpandStateChanged = { [weak self] expanded in
            self?.updateWindowForExpandState(expanded)
        }
    }

    /// Smart Hotkey:
    /// - If collapsed -> expand & focus immediately
    /// - If expanded but buried/unfocused behind another app -> resurface & focus on 1st press
    /// - If expanded AND already active/frontmost -> collapse back to top-left desktop card
    private func toggleFromHotkey() {
        guard let window = cardWindow else { return }
        if !store.isExpanded {
            store.setExpanded(true, flipToBack: false)
        } else if !NSApp.isActive || !window.isKeyWindow || !window.isVisible {
            focusCardWindow()
        } else {
            store.setExpanded(false)
        }
    }

    private func focusCardWindow() {
        guard let window = cardWindow else { return }
        applyWindowLevel(for: store.pinMode, expanded: store.isExpanded)
        NSApp.activate(ignoringOtherApps: true)
        window.makeKeyAndOrderFront(nil)
    }

    /// Anchors expand & collapse cleanly to the TOP-LEFT corner (natural left-to-right flow).
    private func updateWindowForExpandState(_ expanded: Bool) {
        guard let window = cardWindow else { return }
        let targetSize = expanded ? AppConstants.expandedSize : AppConstants.collapsedSize

        let currentFrame = window.frame
        let anchorTopLeft = NSPoint(x: currentFrame.minX, y: currentFrame.maxY)
        var newOrigin = NSPoint(
            x: anchorTopLeft.x,
            y: anchorTopLeft.y - targetSize.height
        )
        newOrigin = clampedOrigin(newOrigin, size: targetSize)
        let targetFrame = NSRect(origin: newOrigin, size: targetSize)

        if expanded {
            applyWindowLevel(for: store.pinMode, expanded: true)
            window.setFrame(targetFrame, display: true, animate: true)
            NSApp.activate(ignoringOtherApps: true)
            window.makeKeyAndOrderFront(nil)
        } else {
            window.setFrame(targetFrame, display: true, animate: true)
            applyWindowLevel(for: store.pinMode, expanded: false)
            if !store.showDesktopIcon {
                window.orderOut(nil)
            }
        }
    }

    private func applyWindowLevel(for mode: WindowPinMode, expanded: Bool) {
        guard let window = cardWindow else { return }
        if expanded {
            window.level = (mode == .floating) ? .floating : .normal
        } else {
            switch mode {
            case .desktop:
                window.level = NSWindow.Level(rawValue: Int(CGWindowLevelForKey(.desktopIconWindow)) + 1)
            case .floating:
                window.level = .floating
            }
        }
    }

    private func persistTopLeftAnchor() {
        guard let window = cardWindow else { return }
        UserDefaults.standard.set(Double(window.frame.minX), forKey: anchorLeftKey)
        UserDefaults.standard.set(Double(window.frame.maxY), forKey: anchorTopKey)
    }

    private func savedOrigin(for size: CGSize) -> NSPoint {
        let defaults = UserDefaults.standard
        if defaults.object(forKey: anchorLeftKey) != nil && defaults.object(forKey: anchorTopKey) != nil {
            let minX = CGFloat(defaults.double(forKey: anchorLeftKey))
            let maxY = CGFloat(defaults.double(forKey: anchorTopKey))
            return clampedOrigin(NSPoint(x: minX, y: maxY - size.height), size: size)
        }
        // Default: upper-left area of main desktop (clean left-to-right expansion!)
        if let screen = NSScreen.main?.visibleFrame {
            return NSPoint(
                x: screen.minX + 36,
                y: screen.maxY - size.height - 36
            )
        }
        return NSPoint(x: 60, y: 650)
    }

    private func clampedOrigin(_ origin: NSPoint, size: CGSize) -> NSPoint {
        let screen = NSScreen.screens.first(where: { $0.frame.contains(origin) }) ?? NSScreen.main
        guard let visible = screen?.visibleFrame else { return origin }
        let x = min(max(origin.x, visible.minX + 8), visible.maxX - size.width - 8)
        let y = min(max(origin.y, visible.minY + 8), visible.maxY - size.height - 8)
        return NSPoint(x: x, y: y)
    }

    // MARK: - Settings Window

    private func openSettingsWindow() {
        if let existing = settingsWindow {
            NSApp.activate(ignoringOtherApps: true)
            existing.makeKeyAndOrderFront(nil)
            return
        }

        let view = SettingsView(store: store)
        let hosting = NSHostingController(rootView: view)
        let win = NSWindow(contentViewController: hosting)
        win.title = "ScratchPad Settings"
        win.styleMask = [.titled, .closable, .miniaturizable]
        win.center()
        win.isReleasedWhenClosed = false
        self.settingsWindow = win

        NSApp.activate(ignoringOtherApps: true)
        win.makeKeyAndOrderFront(nil)
    }
}

// MARK: - Native Full-App Borderless Window with 1-Click Focus & Silky AppKit Dragging

final class CardWindow: NSWindow {
    var isExpandedProvider: (() -> Bool)?
    var onCollapsedClick: (() -> Void)?
    var onDragEnded: (() -> Void)?

    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { true }

    override func sendEvent(_ event: NSEvent) {
        switch event.type {
        case .leftMouseDown:
            let expanded = isExpandedProvider?() ?? false

            // Always activate & focus on first click from any other app or when pinned On Top
            if !NSApp.isActive || !self.isKeyWindow {
                NSApp.activate(ignoringOtherApps: true)
                self.makeKeyAndOrderFront(nil)
            }

            if !expanded {
                // Collapsed card: 100% native drag tracking anywhere on the miniature card
                trackNativeDrag(triggerClickOnStationaryRelease: true)
                return
            } else if isPointInHeaderDragRegion(event.locationInWindow) {
                // Expanded card: native drag tracking on the top header title bar
                trackNativeDrag(triggerClickOnStationaryRelease: false)
                return
            }

        case .rightMouseDown:
            if !NSApp.isActive || !self.isKeyWindow {
                NSApp.activate(ignoringOtherApps: true)
                self.makeKeyAndOrderFront(nil)
            }

        default:
            break
        }

        super.sendEvent(event)
    }

    private func isPointInHeaderDragRegion(_ pt: NSPoint) -> Bool {
        // Card padding is 10pt; header is top 44pt inside card; right ~205pt holds header buttons + flip corner
        let inHeaderY = pt.y >= (frame.height - 54) && pt.y <= (frame.height - 10)
        let inDraggableX = pt.x >= 10 && pt.x <= (frame.width - 210)
        return inHeaderY && inDraggableX
    }

    private func trackNativeDrag(triggerClickOnStationaryRelease: Bool) {
        let startMouse = NSEvent.mouseLocation
        let startOrigin = self.frame.origin
        var didMove = false

        while true {
            guard let nextEvent = self.nextEvent(matching: [.leftMouseDragged, .leftMouseUp]) else {
                break
            }
            let currentMouse = NSEvent.mouseLocation
            let dx = currentMouse.x - startMouse.x
            let dy = currentMouse.y - startMouse.y

            if nextEvent.type == .leftMouseDragged {
                if hypot(dx, dy) >= 4.0 {
                    didMove = true
                }
                if didMove {
                    self.setFrameOrigin(NSPoint(x: startOrigin.x + dx, y: startOrigin.y + dy))
                }
            } else if nextEvent.type == .leftMouseUp {
                if didMove {
                    onDragEnded?()
                } else if triggerClickOnStationaryRelease {
                    onCollapsedClick?()
                }
                break
            }
        }
    }
}
