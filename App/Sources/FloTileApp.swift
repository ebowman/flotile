import AppKit
import FloTileCore
import os

@main
@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    private static let logger = Logger(subsystem: "ie.boboco.FloTile", category: "app")
    private static var delegate: AppDelegate?

    private var statusItemController: StatusItemController?
    private var permissionFlow: AccessibilityPermissionFlow?
    private var settingsModel: SettingsModel?
    private let menuBarIconStatus = MenuBarIconStatus()
    private var session: TileSession?
    private var terminationObserver: NSObjectProtocol?
    private var updateScheduler: AutomaticUpdateScheduler?
    private var iconNoticeFlow: MenuBarIconNoticeFlow?

    static func main() {
        let app = NSApplication.shared
        let delegate = AppDelegate()
        Self.delegate = delegate
        app.delegate = delegate
        app.run()
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        Self.logger.info("FloTile launched")

        #if DEBUG
        if CommandLine.arguments.contains("--self-test-tile") {
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.0) { Self.runSelfTest() }
            return
        }
        if CommandLine.arguments.contains("--self-test-tile-undo") {
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.0) { Self.runUndoSelfTest() }
            return
        }
        if CommandLine.arguments.contains("--self-test-tile-cycle") {
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.0) { Self.runCycleSelfTest() }
            return
        }
        if CommandLine.arguments.contains("--self-test-status-item") {
            Self.runStatusItemSelfTest()
            return
        }
        #endif

        let model = SettingsModel(loginItems: SMAppServiceLoginItem())
        settingsModel = model
        let windowSystem = AXWindowSystem()
        let coordinator = TileCoordinator(windowSystem: windowSystem)
        let session = TileSession(
            coordinator: coordinator,
            windowSystem: windowSystem,
            maximizeOnSecondClick: { [weak model] in model?.maximizeOnSecondClick ?? true }
        )
        self.session = session
        permissionFlow = AccessibilityPermissionFlow(requestTrust: { windowSystem.requestTrust() })
        let presenter = TileOutcomePresenter(
            log: { message in Self.logger.error("\(message, privacy: .public)") },
            onAccessibilityNotGranted: { [weak self] in
                self?.handleAccessibilityNotGranted()
            }
        )
        // Resolved lazily so the controller closures can read the status button.
        weak var controllerRef: StatusItemController?
        let controller = StatusItemController(
            onTile: { screen in
                let outcome = session.handleClick(on: screen)
                let context: TileOutcomePresenter.Context
                switch session.lastDecision {
                case .restore: context = .restoring
                case .maximize: context = .maximizing
                default: context = .tiling
                }
                presenter.present(outcome, context: context)
            },
            canUndo: {
                guard let screen = AppKitScreenProvider.targetScreen(forStatusButton: controllerRef?.statusButton) else {
                    return false
                }
                return session.canUndo(frontmostPID: windowSystem.frontmostApplicationPID(), on: screen)
            },
            onUndo: {
                guard let screen = AppKitScreenProvider.targetScreen(forStatusButton: controllerRef?.statusButton) else {
                    return
                }
                presenter.present(session.undo(on: screen), context: .restoring)
            },
            onOpenSettings: { [weak self] in self?.openSettings() },
            onCheckForUpdates: {
                UpdateChecker.checkForUpdates(currentVersion: Self.currentVersion())
            },
            onQuit: { NSApp.terminate(nil) }
        )
        controllerRef = controller
        statusItemController = controller
        terminationObserver = NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didTerminateApplicationNotification,
            object: nil,
            queue: .main
        ) { note in
            guard let app = note.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication else { return }
            let pid = app.processIdentifier
            MainActor.assumeIsolated {
                session.forget(pid: pid)
                windowSystem.forgetApplication(pid: pid)
            }
        }
        let installed = controller.install()
        if !installed {
            Self.logger.warning("Could not install status item")
        }
        if AutomaticUpdateScheduler.shouldRunAutomatically(
            arguments: CommandLine.arguments, environment: ProcessInfo.processInfo.environment) {
            let flow = MenuBarIconNoticeFlow(openSettings: { [weak self] in self?.openSettings() })
            iconNoticeFlow = flow
            DispatchQueue.main.asyncAfter(deadline: .now() + 2.0) { [weak self] in
                guard let self, let controller = self.statusItemController else { return }
                let verdict = controller.presenceVerdict()
                self.menuBarIconStatus.verdict = verdict
                if verdict.isHidden {
                    Self.logger.warning("Menu bar icon verdict: \(String(describing: verdict), privacy: .public) (install succeeded: \(installed, privacy: .public))")
                } else {
                    Self.logger.info("Menu bar icon verdict: \(String(describing: verdict), privacy: .public)")
                }
                self.iconNoticeFlow?.handle(verdict: verdict, presentNotice: true)
            }
        }

        let scheduler = AutomaticUpdateScheduler(
            isEnabled: { [weak model] in model?.automaticUpdateChecks ?? true },
            minuteOfDay: { [weak model] in model?.automaticUpdateCheckMinute ?? UpdateCheckPolicy.defaultMinuteOfDay },
            store: UpdateCheckStore(),
            check: {
                await UpdateChecker.run(currentVersion: Self.currentVersion(), dependencies: .live,
                                        presentation: .background)
            }
        )
        updateScheduler = scheduler
        if AutomaticUpdateScheduler.shouldRunAutomatically(
            arguments: CommandLine.arguments, environment: ProcessInfo.processInfo.environment) {
            scheduler.start()
        } else {
            Self.logger.info("Automatic update checks disabled for this run")
        }
    }

    private static func currentVersion() -> String {
        Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "0"
    }

    #if DEBUG
    /// `--self-test-status-item`: installs a status item, waits 2 s, prints one JSON
    /// line of the presence signals and verdict, then exits 0. Shows no alert.
    private static func runStatusItemSelfTest() {
        let controller = StatusItemController(
            onTile: { _ in }, canUndo: { false }, onUndo: {},
            onOpenSettings: {}, onCheckForUpdates: {}, onQuit: {})
        _ = controller.install()
        DispatchQueue.main.asyncAfter(deadline: .now() + 2.0) {
            // Capturing `controller` keeps it (and its status item) alive during the wait.
            let signals = controller.presenceSignals()
            let line = SelfTestReport.statusItemJSON(
                signals: signals, verdict: StatusItemPresence.verdict(for: signals),
                itemIsVisibleFlag: controller.itemIsVisibleFlag)
            print(line)
            fflush(stdout)
            exit(0)
        }
    }

    /// Bundle id the self-test must find frontmost (`--self-test-expect-bundle <id>`), if given.
    private static func expectedSelfTestBundle() -> String? {
        let args = CommandLine.arguments
        guard let i = args.firstIndex(of: "--self-test-expect-bundle"), i + 1 < args.count else { return nil }
        return args[i + 1]
    }

    private static func frontmostSelfTestApp() -> (pid: pid_t, bundle: String)? {
        guard let app = NSWorkspace.shared.frontmostApplication else { return nil }
        return (app.processIdentifier, app.bundleIdentifier ?? "unknown")
    }

    /// Fails closed: the frontmost app, or exits 1 with an error JSON when none
    /// exists or it is not the expected bundle. Called before anything is tiled.
    private static func requireSelfTestApp(_ finish: (String, Int32) -> Never) -> (pid: pid_t, bundle: String) {
        guard let front = frontmostSelfTestApp() else {
            finish(SelfTestReport.errorJSON("no frontmost application"), 1)
        }
        if let expected = expectedSelfTestBundle(), expected != front.bundle {
            finish(SelfTestReport.errorJSON(
                "frontmost app is \(front.bundle) (pid \(front.pid)), expected \(expected); nothing was tiled"), 1)
        }
        return front
    }

    /// Live Accessibility self-test (see scripts/live-ax-test.sh): tiles the
    /// frontmost app on the screen under the mouse, re-reads the windows and
    /// prints one JSON line, then exits.
    private static func runSelfTest() {
        func finish(_ line: String, code: Int32) -> Never {
            print(line)
            fflush(stdout)
            exit(code)
        }
        guard let screen = AppKitScreenProvider.targetScreen(forStatusButton: nil) else {
            finish(SelfTestReport.errorJSON("no screen available"), code: 1)
        }
        let windowSystem = AXWindowSystem()
        let coordinator = TileCoordinator(windowSystem: windowSystem)
        // Guard and capture the frontmost app BEFORE tiling; the re-read reuses its pid.
        let front = requireSelfTestApp { finish($0, code: $1) }
        let pid = front.pid
        let outcome = coordinator.tile(on: screen)
        var frames: [CGRect] = []
        var ignored: [CGRect] = []
        do {
            (frames, ignored) = try rereadWindows(windowSystem, pid: pid, on: screen)
        } catch {
            finish(SelfTestReport.errorJSON(String(describing: error)), code: 1)
        }
        finish(SelfTestReport.json(app: front.bundle, outcome: outcome.selfTestLabel, screen: screen.visibleFrame,
                                   frames: frames, ignored: ignored), code: 0)
    }

    /// Eligible window frames (reading order) and ignored window frames of `pid`.
    private static func rereadWindows(_ windowSystem: AXWindowSystem, pid: pid_t,
                                      on screen: ScreenInfo) throws -> (frames: [CGRect], ignored: [CGRect]) {
        let all = try windowSystem.windows(forApplication: pid)
        let eligible = WindowSelector.eligibleWindows(all, on: screen)
        let eligibleIDs = Set(eligible.map(\.id))
        return (WindowSelector.readingOrder(eligible).map(\.frame),
                all.filter { !eligibleIDs.contains($0.id) }.map(\.frame))
    }

    /// Live undo self-test: click, wait 1 s, click again; prints one JSON line.
    private static func runUndoSelfTest() {
        func finish(_ line: String, code: Int32) -> Never {
            print(line)
            fflush(stdout)
            exit(code)
        }
        guard let screen = AppKitScreenProvider.targetScreen(forStatusButton: nil) else {
            finish(SelfTestReport.errorJSON("no screen available"), code: 1)
        }
        let windowSystem = AXWindowSystem()
        let coordinator = TileCoordinator(windowSystem: windowSystem)
        let session = TileSession(coordinator: coordinator, windowSystem: windowSystem)
        let front = requireSelfTestApp { finish($0, code: $1) }
        let pid = front.pid
        let outcome1 = session.handleClick(on: screen)
        let frames1: [CGRect]
        do { frames1 = try rereadWindows(windowSystem, pid: pid, on: screen).frames } catch {
            finish(SelfTestReport.errorJSON(String(describing: error)), code: 1)
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.0) {
            let outcome2 = session.handleClick(on: screen)
            let frames2: [CGRect]
            do { frames2 = try rereadWindows(windowSystem, pid: pid, on: screen).frames } catch {
                finish(SelfTestReport.errorJSON(String(describing: error)), code: 1)
            }
            finish(SelfTestReport.undoJSON(first: (outcome1.selfTestLabel, frames1),
                                           second: (outcome2.selfTestLabel, frames2),
                                           screen: screen.visibleFrame, app: front.bundle), code: 0)
        }
    }

    /// On-screen normal-layer window numbers of `pid`, front to back.
    private static func windowOrder(pid: pid_t) -> [Int] {
        let list = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements],
                                              kCGNullWindowID) as? [[String: Any]] ?? []
        return list.compactMap { info in
            guard (info[kCGWindowOwnerPID as String] as? Int).map({ pid_t($0) }) == pid,
                  (info[kCGWindowLayer as String] as? Int) == 0,
                  let number = info[kCGWindowNumber as String] as? Int else { return nil }
            return number
        }
    }

    /// Live cycle self-test: click, 1 s, click, 1 s, click (tile, maximize, restore);
    /// prints one JSON line.
    private static func runCycleSelfTest() {
        func finish(_ line: String, code: Int32) -> Never {
            print(line)
            fflush(stdout)
            exit(code)
        }
        guard let screen = AppKitScreenProvider.targetScreen(forStatusButton: nil) else {
            finish(SelfTestReport.errorJSON("no screen available"), code: 1)
        }
        let windowSystem = AXWindowSystem()
        let coordinator = TileCoordinator(windowSystem: windowSystem)
        let session = TileSession(coordinator: coordinator, windowSystem: windowSystem,
                                  maximizeOnSecondClick: { true })
        let front = requireSelfTestApp { finish($0, code: $1) }
        let pid = front.pid
        func step() -> SelfTestReport.Phase {
            let outcome = session.handleClick(on: screen)
            do {
                let frames = try rereadWindows(windowSystem, pid: pid, on: screen).frames
                return (outcome.selfTestLabel, frames, windowOrder(pid: pid))
            } catch {
                finish(SelfTestReport.errorJSON(String(describing: error)), code: 1)
            }
        }
        let first = step()
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.0) {
            let second = step()
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.0) {
                let third = step()
                finish(SelfTestReport.cycleJSON(first: first, second: second, third: third,
                                                screen: screen.visibleFrame, app: front.bundle), code: 0)
            }
        }
    }
    #endif

    private func handleAccessibilityNotGranted() {
        Self.logger.info("Accessibility not granted")
        permissionFlow?.present()
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        Self.logger.info("Reopen requested")
        if let controller = statusItemController {
            menuBarIconStatus.verdict = controller.presenceVerdict()
        }
        openSettings()
        return false
    }

    private func openSettings() {
        Self.logger.info("Settings requested")
        guard let settingsModel else { return }
        SettingsWindowController.showShared(
            model: settingsModel,
            iconStatus: menuBarIconStatus,
            onOpenMenuBarSettings: { Self.openMenuBarSettings() },
            onQuit: { NSApp.terminate(nil) })
    }

    static func openMenuBarSettings(opener: (URL) -> Bool = { NSWorkspace.shared.open($0) }) {
        if !opener(MenuBarIconCopy.settingsURL) {
            logger.warning("Could not open Menu Bar settings")
        }
    }
}
