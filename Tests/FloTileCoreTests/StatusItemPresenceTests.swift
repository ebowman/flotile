import CoreGraphics
import XCTest
@testable import FloTileCore

final class StatusItemPresenceTests: XCTestCase {
    private let screen1 = CGRect(x: 0, y: 0, width: 1000, height: 800)
    private let screen2 = CGRect(x: 1000, y: 0, width: 1000, height: 800)

    private func signals(
        hasButton: Bool = true,
        frame: CGRect? = CGRect(x: 900, y: 780, width: 24, height: 20),
        visible: Bool = true,
        screens: [CGRect]? = nil
    ) -> StatusItemSignals {
        StatusItemSignals(
            hasButton: hasButton, windowFrame: frame, windowIsVisibleOnScreen: visible,
            screenFrames: screens ?? [screen1])
    }

    private func verdict(_ s: StatusItemSignals) -> StatusItemVerdict {
        StatusItemPresence.verdict(for: s)
    }

    func testNoButton() {
        XCTAssertEqual(verdict(signals(hasButton: false)), .hidden(.noButton))
    }

    func testNoWindow() {
        XCTAssertEqual(verdict(signals(frame: nil)), .hidden(.noWindow))
    }

    func testEmptyFrameIsOffScreen() {
        XCTAssertEqual(
            verdict(signals(frame: CGRect(x: 10, y: 10, width: 0, height: 20))),
            .hidden(.offScreen))
        XCTAssertEqual(
            verdict(signals(frame: CGRect(x: 10, y: 10, width: 20, height: 0))),
            .hidden(.offScreen))
    }

    func testNoScreensIsOffScreen() {
        XCTAssertEqual(verdict(signals(screens: [])), .hidden(.offScreen))
    }

    func testFrameOutsideAllScreens() {
        XCTAssertEqual(
            verdict(signals(frame: CGRect(x: -500, y: 0, width: 24, height: 20))),
            .hidden(.offScreen))
    }

    func testEdgeTouchOnlyIsOffScreen() {
        XCTAssertEqual(
            verdict(signals(frame: CGRect(x: 1000, y: 100, width: 24, height: 20))),
            .hidden(.offScreen))
    }

    func testOccluded() {
        XCTAssertEqual(verdict(signals(visible: false)), .hidden(.occluded))
    }

    func testVisible() {
        XCTAssertEqual(verdict(signals()), .visible)
    }

    func testVisibleOnSecondScreen() {
        let s = signals(
            frame: CGRect(x: 1900, y: 780, width: 24, height: 20), screens: [screen1, screen2])
        XCTAssertEqual(verdict(s), .visible)
    }

    func testOrdering() {
        XCTAssertEqual(verdict(signals(hasButton: false, frame: nil)), .hidden(.noButton))
        XCTAssertEqual(
            verdict(signals(frame: CGRect(x: 0, y: 0, width: 0, height: 0), visible: false)),
            .hidden(.offScreen))
    }

    func testIsHidden() {
        XCTAssertFalse(StatusItemVerdict.visible.isHidden)
        for reason in StatusItemHiddenReason.allCases {
            XCTAssertTrue(StatusItemVerdict.hidden(reason).isHidden)
        }
    }

    func testShouldPresent() {
        let hidden = StatusItemVerdict.hidden(.noWindow)
        XCTAssertTrue(StatusItemNoticePolicy.shouldPresent(verdict: hidden, suppressed: false))
        XCTAssertFalse(StatusItemNoticePolicy.shouldPresent(verdict: hidden, suppressed: true))
        XCTAssertFalse(
            StatusItemNoticePolicy.shouldPresent(verdict: .visible, suppressed: false))
        XCTAssertFalse(StatusItemNoticePolicy.shouldPresent(verdict: .visible, suppressed: true))
        XCTAssertEqual(StatusItemNoticePolicy.suppressedKey, "statusItemHiddenNoticeSuppressed")
    }
}
