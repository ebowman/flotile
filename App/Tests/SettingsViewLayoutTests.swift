import AppKit
import SwiftUI
import XCTest
import FloTileCore
@testable import FloTile

@MainActor
final class SettingsViewLayoutTests: XCTestCase {
    private var suiteNames: [String] = []

    override func tearDown() async throws {
        for name in suiteNames { UserDefaults().removePersistentDomain(forName: name) }
        suiteNames = []
        try await super.tearDown()
    }

    private func makeModel() -> SettingsModel {
        let name = "FloTileTests-" + UUID().uuidString
        suiteNames.append(name)
        return SettingsModel(loginItems: FakeLoginItemService(), defaults: UserDefaults(suiteName: name)!)
    }

    func testSettingsViewHasRealFittingSize() {
        let model = makeModel()
        let controller = NSHostingController(rootView: SettingsView(model: model, iconStatus: MenuBarIconStatus(), onOpenMenuBarSettings: {}, onQuit: {}))
        controller.view.layoutSubtreeIfNeeded()
        let size = controller.view.fittingSize
        XCTAssertGreaterThanOrEqual(size.height, 160, "fittingSize was \(size)")
        XCTAssertGreaterThanOrEqual(size.width, 200, "fittingSize was \(size)")
    }

    func testSharedSettingsWindowIsSizedToItsContent() throws {
        SettingsWindowController.showShared(model: makeModel(), iconStatus: MenuBarIconStatus(), onOpenMenuBarSettings: {}, onQuit: {})
        let window = try XCTUnwrap(SettingsWindowController.sharedWindowForTesting)
        window.layoutIfNeeded()
        let content = try XCTUnwrap(window.contentView)
        let fitting = try XCTUnwrap(window.contentViewController).view.fittingSize.height
        XCTAssertGreaterThanOrEqual(content.frame.height, 40, "content height \(content.frame.height)")
        XCTAssertGreaterThanOrEqual(content.frame.height, fitting - 1, "content \(content.frame.height) vs fitting \(fitting)")
        XCTAssertFalse(content.subviews.isEmpty)
    }

    func testSharedSettingsWindowFitsHiddenIconNotice() throws {
        let status = MenuBarIconStatus()
        status.verdict = .hidden(.offScreen)
        SettingsWindowController.resetSharedForTesting()
        defer { SettingsWindowController.resetSharedForTesting() }
        SettingsWindowController.showShared(model: makeModel(), iconStatus: status, onOpenMenuBarSettings: {}, onQuit: {})
        let window = try XCTUnwrap(SettingsWindowController.sharedWindowForTesting)
        window.layoutIfNeeded()
        let content = try XCTUnwrap(window.contentView)
        let fitting = try XCTUnwrap(window.contentViewController).view.fittingSize.height
        XCTAssertGreaterThanOrEqual(content.frame.height, fitting - 1, "content \(content.frame.height) vs fitting \(fitting)")
    }

    private func fittingHeight(_ status: MenuBarIconStatus) -> CGFloat {
        let view = SettingsView(model: makeModel(), iconStatus: status, onOpenMenuBarSettings: {}, onQuit: {})
        let controller = NSHostingController(rootView: view)
        controller.view.layoutSubtreeIfNeeded()
        return controller.view.fittingSize.height
    }

    func testHiddenVerdictMakesViewTaller() {
        let hidden = MenuBarIconStatus()
        hidden.verdict = .hidden(.noWindow)
        XCTAssertGreaterThan(fittingHeight(hidden), fittingHeight(MenuBarIconStatus()))
    }

    func testSharedWindowGrowsLiveWhenVerdictFlipsToHidden() throws {
        let status = MenuBarIconStatus()
        SettingsWindowController.resetSharedForTesting()
        defer { SettingsWindowController.resetSharedForTesting() }
        SettingsWindowController.showShared(model: makeModel(), iconStatus: status, onOpenMenuBarSettings: {}, onQuit: {})
        let window = try XCTUnwrap(SettingsWindowController.sharedWindowForTesting)
        window.layoutIfNeeded()
        let before = window.frame.height
        status.verdict = .hidden(.occluded)
        let grew = expectation(description: "window grows")
        Task { @MainActor in
            for _ in 0..<50 {
                window.layoutIfNeeded()
                if window.frame.height > before { break }
                try? await Task.sleep(nanoseconds: 50_000_000)
            }
            grew.fulfill()
        }
        wait(for: [grew], timeout: 5)
        XCTAssertGreaterThan(window.frame.height, before)
        status.verdict = .visible
    }

    func testButtonActionsInvokeTheSuppliedClosures() {
        var quits = 0
        var opens = 0
        let view = SettingsView(model: makeModel(), iconStatus: MenuBarIconStatus(),
                                onOpenMenuBarSettings: { opens += 1 }, onQuit: { quits += 1 })
        view.performQuit()
        XCTAssertEqual(quits, 1); XCTAssertEqual(opens, 0)
        view.performOpenMenuBarSettings()
        XCTAssertEqual(quits, 1); XCTAssertEqual(opens, 1)
    }

    func testOpenMenuBarSettingsUsesSettingsURLAndToleratesFailure() {
        var opened: [URL] = []
        AppDelegate.openMenuBarSettings(opener: { opened.append($0); return false })
        XCTAssertEqual(opened, [MenuBarIconCopy.settingsURL])
    }
}
