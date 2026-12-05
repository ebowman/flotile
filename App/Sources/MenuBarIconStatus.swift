import Combine
import FloTileCore

/// Observable holder for whether the menu bar icon is visible, shared with the Settings window.
@MainActor
final class MenuBarIconStatus: ObservableObject {
    @Published var verdict: StatusItemVerdict = .visible
}
