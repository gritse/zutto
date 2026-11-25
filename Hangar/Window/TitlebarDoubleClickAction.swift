//
//  TitlebarDoubleClickAction.swift
//  Hangar
//

/// What a double-click on the title bar does, as chosen in System Settings under
/// "Double-click a window's title bar to".
nonisolated enum TitlebarDoubleClickAction: Equatable, Sendable {
    /// Fill the screen, or go back to the size before: what the window's zoom does.
    case zoom

    case minimize

    case nothing

    /// The global defaults key System Settings writes the choice to.
    static let defaultsKey = "AppleActionOnDoubleClick"

    /// The action for the value of `AppleActionOnDoubleClick`. A system that never had
    /// the setting changed has no value, which means the window zooms.
    init(defaultsValue: String?) {
        switch defaultsValue {
        case "Minimize":
            self = .minimize

        case "None":
            self = .nothing

        default:
            self = .zoom
        }
    }
}
