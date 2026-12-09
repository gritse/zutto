//
//  WorkspacesStore+Appearing.swift
//  ZuttoTests
//

@testable import Zutto

extension WorkspacesStore {
    /// The window's appearance as `WindowView` makes it: the settings are read first,
    /// so that the window appears with them, `background-sessions` among them.
    func appear() {
        send(.config(.appearanceChanged(isDark: false)))
        send(.windowAppeared)
    }
}
