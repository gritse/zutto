//
//  SettingsWindowRequest.swift
//  Zutto
//

/// What the settings window is asked to do. Only SwiftUI opens and closes it, from a
/// view: the state carries the request there, as it does for `windowGridToApply`.
nonisolated enum SettingsWindowRequest: Equatable, Sendable {
    case open
    case close
}
