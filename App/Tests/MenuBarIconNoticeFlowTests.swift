import AppKit
import FloTileCore
import XCTest
@testable import FloTile

@MainActor
final class MenuBarIconNoticeFlowTests: XCTestCase {
    private var suiteName = ""
    private var defaults: UserDefaults!
    private var alerts: [NSAlert] = []
    private var urls: [URL] = []
    private var settingsOpens = 0

    override func setUp() {
        super.setUp()
        suiteName = "MenuBarIconNoticeFlowTests-\(UUID().uuidString)"
        defaults = UserDefaults(suiteName: suiteName)
        alerts = []; urls = []; settingsOpens = 0
    }

    override func tearDown() {
        defaults.removePersistentDomain(forName: suiteName)
        defaults = nil
        super.tearDown()
    }

    private func makeFlow(response: NSApplication.ModalResponse, checkSuppression: Bool = false) -> MenuBarIconNoticeFlow {
        MenuBarIconNoticeFlow(
            defaults: defaults,
            openURL: { [unowned self] in urls.append($0); return true },
            openSettings: { [unowned self] in settingsOpens += 1 },
            runAlert: { [unowned self] alert in
                alerts.append(alert)
                if checkSuppression { alert.suppressionButton?.state = .on }
                return response
            })
    }

    func testVisiblePresentsNothing() {
        let flow = makeFlow(response: .alertFirstButtonReturn)
        flow.handle(verdict: .visible, presentNotice: true)
        XCTAssertTrue(alerts.isEmpty)
        XCTAssertFalse(flow.lastPresented)
    }

    func testHiddenPresentsOnceWithThreeButtons() {
        let flow = makeFlow(response: .alertThirdButtonReturn)
        flow.handle(verdict: .hidden(.occluded), presentNotice: true)
        XCTAssertEqual(alerts.count, 1)
        XCTAssertTrue(flow.lastPresented)
        XCTAssertEqual(alerts[0].buttons.map(\.title),
                       [MenuBarIconCopy.openMenuBarSettingsButton, "Open FlöTile Settings", "OK"])
        XCTAssertTrue(alerts[0].showsSuppressionButton)
        XCTAssertEqual(alerts[0].messageText, MenuBarIconCopy.noticeTitle)
        XCTAssertEqual(alerts[0].informativeText, MenuBarIconCopy.alertNoticeBody)
        XCTAssertTrue(urls.isEmpty)
        XCTAssertEqual(settingsOpens, 0)
        XCTAssertFalse(defaults.bool(forKey: StatusItemNoticePolicy.suppressedKey))
    }

    func testFirstButtonOpensMenuBarSettings() {
        makeFlow(response: .alertFirstButtonReturn).handle(verdict: .hidden(.noButton), presentNotice: true)
        XCTAssertEqual(urls, [MenuBarIconCopy.settingsURL])
        XCTAssertEqual(settingsOpens, 0)
    }

    func testSecondButtonOpensFloTileSettings() {
        makeFlow(response: .alertSecondButtonReturn).handle(verdict: .hidden(.noButton), presentNotice: true)
        XCTAssertTrue(urls.isEmpty)
        XCTAssertEqual(settingsOpens, 1)
    }

    func testSuppressionPersistsAndBlocksSecondPresentation() {
        let flow = makeFlow(response: .alertThirdButtonReturn, checkSuppression: true)
        flow.handle(verdict: .hidden(.offScreen), presentNotice: true)
        XCTAssertTrue(defaults.bool(forKey: StatusItemNoticePolicy.suppressedKey))
        flow.handle(verdict: .hidden(.offScreen), presentNotice: true)
        XCTAssertEqual(alerts.count, 1)
        XCTAssertFalse(flow.lastPresented)
    }

    func testPresentNoticeFalseNeverPresents() {
        let flow = makeFlow(response: .alertFirstButtonReturn)
        flow.handle(verdict: .hidden(.noWindow), presentNotice: false)
        XCTAssertTrue(alerts.isEmpty)
        XCTAssertFalse(flow.lastPresented)
    }
}
