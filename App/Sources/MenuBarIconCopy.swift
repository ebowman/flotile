import Foundation

/// User-facing copy for the "menu bar icon isn't showing" notice.
/// Deliberately avoids naming a System Settings breadcrumb or switch label:
/// pane titles differ across macOS versions.
enum MenuBarIconCopy {
    static let noticeTitle = "FlöTile's menu bar icon isn't showing"
    private static let noticeCauses = """
        macOS may be set not to allow FlöTile in the menu bar, or the menu bar may be too full to fit its icon. \
        If macOS already allows it, a menu bar manager such as Bartender or Dimble may be hiding it. \
        FlöTile is still running.
        """
    static let settingsNoticeBody = """
        \(noticeCauses) Opening FlöTile again from Finder or Spotlight always brings up this Settings window.
        """
    static let alertNoticeBody = """
        \(noticeCauses) Opening FlöTile again from Finder or Spotlight always brings up FlöTile's Settings window.
        """
    static let openMenuBarSettingsButton = "Open Menu Bar Settings"
    static let settingsURLString = "x-apple.systempreferences:com.apple.ControlCenter-Settings.extension"

    /// Guarded by a unit test proving the constant parses.
    static var settingsURL: URL { URL(string: settingsURLString)! }
}
