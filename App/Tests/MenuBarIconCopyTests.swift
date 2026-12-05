import XCTest
@testable import FloTile

final class MenuBarIconCopyTests: XCTestCase {
    func testSettingsURLConstantParses() {
        XCTAssertNotNil(URL(string: MenuBarIconCopy.settingsURLString))
        XCTAssertEqual(MenuBarIconCopy.settingsURL.scheme, "x-apple.systempreferences")
    }

    func testBodyNamesNoBreadcrumb() {
        XCTAssertFalse(MenuBarIconCopy.noticeBody.contains("Privacy"))
        XCTAssertFalse(MenuBarIconCopy.noticeBody.contains(">"))
        XCTAssertFalse(MenuBarIconCopy.noticeTitle.isEmpty)
        XCTAssertFalse(MenuBarIconCopy.openMenuBarSettingsButton.isEmpty)
    }
}
