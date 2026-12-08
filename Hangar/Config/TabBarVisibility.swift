//
//  TabBarVisibility.swift
//  Hangar
//

/// When a workspace shows its tab strip, in the words of the `window-show-tab-bar` setting.
nonisolated enum TabBarVisibility: String, CaseIterable, Sendable {
    /// Whatever the number of tabs.
    case always

    /// Only with more than one tab.
    case auto

    /// Not at all.
    case never

    /// Whether a workspace with that many tabs shows its tab strip.
    func shows(tabCount: Int) -> Bool {
        switch self {
        case .always: true
        case .auto: tabCount > 1
        case .never: false
        }
    }
}
