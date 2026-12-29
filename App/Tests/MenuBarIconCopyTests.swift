import XCTest
@testable import FloTile

final class MenuBarIconCopyTests: XCTestCase {
    func testSettingsURLConstantParses() {
        XCTAssertNotNil(URL(string: MenuBarIconCopy.settingsURLString))
        XCTAssertEqual(MenuBarIconCopy.settingsURL.scheme, "x-apple.systempreferences")
    }

    func testBodyNamesNoBreadcrumb() {
        for body in [MenuBarIconCopy.settingsNoticeBody, MenuBarIconCopy.alertNoticeBody] {
            XCTAssertFalse(body.contains("Privacy"))
            XCTAssertFalse(body.contains(">"))
            XCTAssertTrue(body.contains("a menu bar manager such as Bartender or Dimble"))
            XCTAssertTrue(body.contains("too full"))
            XCTAssertFalse(body.contains("\n"))
        }
        XCTAssertFalse(MenuBarIconCopy.noticeTitle.isEmpty)
        XCTAssertFalse(MenuBarIconCopy.openMenuBarSettingsButton.isEmpty)
    }

    func testOnlySettingsBodyRefersToThisWindow() {
        XCTAssertFalse(MenuBarIconCopy.alertNoticeBody.contains("this Settings window"))
        XCTAssertTrue(MenuBarIconCopy.settingsNoticeBody.contains("this Settings window"))
    }
}
