import CoreGraphics
import Foundation

/// Raw signals gathered from the app's status item. `windowFrame == nil` means the
/// status item button has no window.
public struct StatusItemSignals: Equatable, Sendable {
    public var hasButton: Bool
    public var windowFrame: CGRect?
    public var windowIsVisibleOnScreen: Bool
    public var screenFrames: [CGRect]

    public init(
        hasButton: Bool, windowFrame: CGRect?, windowIsVisibleOnScreen: Bool,
        screenFrames: [CGRect]
    ) {
        self.hasButton = hasButton
        self.windowFrame = windowFrame
        self.windowIsVisibleOnScreen = windowIsVisibleOnScreen
        self.screenFrames = screenFrames
    }
}

public enum StatusItemHiddenReason: String, Equatable, Sendable, CaseIterable {
    case noButton, noWindow, offScreen, occluded
}

public enum StatusItemVerdict: Equatable, Sendable {
    case visible
    case hidden(StatusItemHiddenReason)

    public var isHidden: Bool {
        if case .hidden = self { return true }
        return false
    }
}

/// Decides from raw signals whether the menu bar icon is visible to the user.
public enum StatusItemPresence {
    public static func verdict(for signals: StatusItemSignals) -> StatusItemVerdict {
        guard signals.hasButton else { return .hidden(.noButton) }
        guard let frame = signals.windowFrame else { return .hidden(.noWindow) }
        if frame.width <= 0 || frame.height <= 0 { return .hidden(.offScreen) }
        let onScreen = signals.screenFrames.contains { screen in
            let overlap = screen.intersection(frame)
            return !overlap.isNull && overlap.width > 0 && overlap.height > 0
        }
        guard onScreen else { return .hidden(.offScreen) }
        guard signals.windowIsVisibleOnScreen else { return .hidden(.occluded) }
        return .visible
    }
}

/// Decides whether to show the "icon is hidden" notice.
public enum StatusItemNoticePolicy {
    public static let suppressedKey = "statusItemHiddenNoticeSuppressed"

    public static func shouldPresent(verdict: StatusItemVerdict, suppressed: Bool) -> Bool {
        verdict.isHidden && !suppressed
    }
}
