import AppKit
import FloTileCore

@MainActor
final class MenuBarIconNoticeFlow {
    private let defaults: UserDefaults
    private let openURL: (URL) -> Bool
    private let openSettings: () -> Void
    private let runAlert: (NSAlert) -> NSApplication.ModalResponse

    private(set) var lastPresented = false

    init(
        defaults: UserDefaults = .standard,
        openURL: @escaping (URL) -> Bool = { NSWorkspace.shared.open($0) },
        openSettings: @escaping () -> Void,
        runAlert: ((NSAlert) -> NSApplication.ModalResponse)? = nil
    ) {
        self.defaults = defaults
        self.openURL = openURL
        self.openSettings = openSettings
        self.runAlert = runAlert ?? { alert in
            NSApp.activate(ignoringOtherApps: true)
            return alert.runModal()
        }
    }

    func handle(verdict: StatusItemVerdict, presentNotice: Bool) {
        lastPresented = false
        guard verdict.isHidden, presentNotice else { return }
        let suppressed = defaults.bool(forKey: StatusItemNoticePolicy.suppressedKey)
        guard StatusItemNoticePolicy.shouldPresent(verdict: verdict, suppressed: suppressed) else { return }

        let alert = NSAlert()
        alert.messageText = MenuBarIconCopy.noticeTitle
        alert.informativeText = MenuBarIconCopy.alertNoticeBody
        alert.alertStyle = .informational
        alert.showsSuppressionButton = true
        alert.addButton(withTitle: MenuBarIconCopy.openMenuBarSettingsButton)
        alert.addButton(withTitle: "Open FlöTile Settings")
        alert.addButton(withTitle: "OK")

        lastPresented = true
        let response = runAlert(alert)
        if alert.suppressionButton?.state == .on {
            defaults.set(true, forKey: StatusItemNoticePolicy.suppressedKey)
        }
        switch response {
        case .alertFirstButtonReturn: _ = openURL(MenuBarIconCopy.settingsURL)
        case .alertSecondButtonReturn: openSettings()
        default: break
        }
    }
}
