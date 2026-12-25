//
//  PhoneTerminals.swift
//  ZuttoTerminal
//

#if os(iOS)

internal import UIKit
internal import ZuttoEngine

/// What shows the open tab's sessions on the phone: for each attach a shell of the
/// shared library with a view of this library's own, in the surface the engine names.
final class PhoneTerminals: TerminalShowing {
    /// The one every surface of an app brings.
    static let shared = PhoneTerminals()

    /// Whether the app is in front, so that a view can be made: one made while the
    /// app counts as in the background would be handed to a terminal that draws
    /// nothing until the app was left and came back once more.
    private let isAppActive: () -> Bool

    /// - Parameter isAppActive: Whether the app is in front. Tests, which run in no
    ///   app, say so themselves.
    init(isAppActive: @escaping () -> Bool = { UIApplication.shared.applicationState == .active }) {
        self.isAppActive = isAppActive
    }

    func shell(for session: TabSession) -> any TabShelling {
        PhoneShell(session: session, isAppActive: isAppActive)
    }
}

#endif
