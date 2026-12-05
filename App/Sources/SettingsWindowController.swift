import AppKit
import FloTileCore
import SwiftUI

/// Singleton settings window hosting `SettingsView`.
@MainActor
final class SettingsWindowController: NSWindowController {
    private static var shared: SettingsWindowController?

    static var sharedWindowForTesting: NSWindow? { shared?.window }

    /// Closes and discards the singleton so a test can supply its own `MenuBarIconStatus`.
    static func resetSharedForTesting() {
        shared?.window?.close()
        shared = nil
    }

    static func showShared(
        model: SettingsModel,
        iconStatus: MenuBarIconStatus,
        onOpenMenuBarSettings: @escaping () -> Void,
        onQuit: @escaping () -> Void
    ) {
        let controller: SettingsWindowController
        if let existing = shared {
            controller = existing
        } else {
            controller = SettingsWindowController(
                model: model, iconStatus: iconStatus,
                onOpenMenuBarSettings: onOpenMenuBarSettings, onQuit: onQuit)
            shared = controller
        }
        NSApp.activate(ignoringOtherApps: true)
        controller.window?.makeKeyAndOrderFront(nil)
    }

    private convenience init(
        model: SettingsModel,
        iconStatus: MenuBarIconStatus,
        onOpenMenuBarSettings: @escaping () -> Void,
        onQuit: @escaping () -> Void
    ) {
        let host = NSHostingController(rootView: SettingsView(
            model: model, iconStatus: iconStatus,
            onOpenMenuBarSettings: onOpenMenuBarSettings, onQuit: onQuit))
        host.sizingOptions = [.preferredContentSize]
        host.view.layoutSubtreeIfNeeded()
        let window = NSWindow(contentViewController: host)
        window.title = "FlöTile Settings"
        window.styleMask = [.titled, .closable]
        window.setContentSize(host.view.fittingSize)
        window.isReleasedWhenClosed = false
        window.center()
        self.init(window: window)
    }
}
