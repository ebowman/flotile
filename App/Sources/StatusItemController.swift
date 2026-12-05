import AppKit
import FloTileCore
import os

/// Owns the menu-bar `NSStatusItem`: plain click tiles, option/right/control click shows the menu.
@MainActor
final class StatusItemController: NSObject {
    private static let logger = Logger(subsystem: "ie.boboco.FloTile", category: "statusitem")

    private var statusItem: NSStatusItem?
    private let onTile: (ScreenInfo) -> Void
    private let canUndo: () -> Bool
    private let onUndo: () -> Void
    private let onOpenSettings: () -> Void
    private let onCheckForUpdates: () -> Void
    private let onQuit: () -> Void

    init(
        onTile: @escaping (ScreenInfo) -> Void,
        canUndo: @escaping () -> Bool,
        onUndo: @escaping () -> Void,
        onOpenSettings: @escaping () -> Void,
        onCheckForUpdates: @escaping () -> Void,
        onQuit: @escaping () -> Void
    ) {
        self.onTile = onTile
        self.canUndo = canUndo
        self.onUndo = onUndo
        self.onOpenSettings = onOpenSettings
        self.onCheckForUpdates = onCheckForUpdates
        self.onQuit = onQuit
        super.init()
    }

    var statusButton: NSStatusBarButton? { statusItem?.button }

    /// The system's `NSStatusItem.isVisible` flag; false when not installed.
    var itemIsVisibleFlag: Bool { statusItem?.isVisible ?? false }

    /// Reads the real status item state into Core's presence signals.
    func presenceSignals(screenFrames: [CGRect] = NSScreen.screens.map(\.frame)) -> StatusItemSignals {
        guard let button = statusItem?.button else {
            return StatusItemSignals(hasButton: false, windowFrame: nil,
                                     windowIsVisibleOnScreen: false, screenFrames: screenFrames)
        }
        return StatusItemSignals(
            hasButton: true,
            windowFrame: button.window?.frame,
            windowIsVisibleOnScreen: button.window?.occlusionState.contains(.visible) ?? false,
            screenFrames: screenFrames)
    }

    func presenceVerdict() -> StatusItemVerdict {
        StatusItemPresence.verdict(for: presenceSignals())
    }

    /// Returns false (creating nothing) if the system gave no button.
    @discardableResult
    func install() -> Bool {
        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        guard let button = item.button else {
            NSStatusBar.system.removeStatusItem(item)
            return false
        }
        let image = NSImage(systemSymbolName: "square.grid.2x2", accessibilityDescription: "FlöTile")
        image?.isTemplate = true
        button.image = image
        button.toolTip = "FlöTile — click to tile the front app's windows"
        button.target = self
        button.action = #selector(statusItemClicked(_:))
        button.sendAction(on: [.leftMouseUp, .rightMouseUp])
        statusItem = item
        return true
    }

    @objc private func statusItemClicked(_ sender: Any?) {
        let button: ClickButton
        let modifiers: ClickModifiers
        if let event = NSApp.currentEvent {
            button = EventMapping.clickButton(for: event.type)
            modifiers = EventMapping.clickModifiers(from: event.modifierFlags)
        } else {
            button = .left
            modifiers = []
        }
        dispatch(ClickAction.action(for: button, modifiers: modifiers))
    }

    func dispatch(_ action: ClickAction) {
        switch action {
        case .tile:
            if let screen = AppKitScreenProvider.targetScreen(forStatusButton: statusItem?.button) {
                onTile(screen)
            } else {
                Self.logger.warning("No target screen; skipping tile")
            }
        case .showMenu:
            showMenu()
        case .ignore:
            break
        }
    }

    func buildMenu() -> NSMenu {
        let menu = NSMenu()
        menu.autoenablesItems = false
        // canUndo is evaluated here, at build time: showMenu builds the menu before
        // performClick, so the frontmost app is the one the user was working in.
        let about = NSMenuItem(title: "About FlöTile", action: #selector(aboutItemSelected), keyEquivalent: "")
        about.target = self
        menu.addItem(about)
        menu.addItem(NSMenuItem.separator())
        let undo = NSMenuItem(title: "Undo Tiling", action: #selector(undoItemSelected), keyEquivalent: "")
        undo.target = self
        undo.isEnabled = canUndo()
        menu.addItem(undo)
        menu.addItem(NSMenuItem.separator())
        let settings = NSMenuItem(title: "Settings…", action: #selector(settingsItemSelected), keyEquivalent: ",")
        settings.target = self
        menu.addItem(settings)
        let updates = NSMenuItem(title: "Check for Updates…", action: #selector(checkForUpdatesItemSelected), keyEquivalent: "")
        updates.target = self
        menu.addItem(updates)
        menu.addItem(NSMenuItem.separator())
        let quit = NSMenuItem(title: "Quit FlöTile", action: #selector(quitItemSelected), keyEquivalent: "q")
        quit.target = self
        menu.addItem(quit)
        return menu
    }

    private func showMenu() {
        guard let item = statusItem, let button = item.button else {
            Self.logger.warning("showMenu without installed status item")
            return
        }
        item.menu = buildMenu()
        button.performClick(nil)
        // Clearing restores plain-click action behaviour.
        item.menu = nil
    }

    @objc private func aboutItemSelected() { AboutPanelPresenter.show() }
    @objc private func undoItemSelected() { onUndo() }
    @objc private func settingsItemSelected() { onOpenSettings() }
    @objc private func checkForUpdatesItemSelected() { onCheckForUpdates() }
    @objc private func quitItemSelected() { onQuit() }
}
