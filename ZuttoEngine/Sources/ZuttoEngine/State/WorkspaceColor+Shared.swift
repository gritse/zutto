//
//  WorkspaceColor+Shared.swift
//  ZuttoEngine
//

internal import ZuttoClient

nonisolated extension WorkspaceColor {
    /// The engine's colour for one the shared library names, which are the colours a
    /// Mac's picker has. The engine has a type of its own, as no type of the shared
    /// library is in its interface, and this is where the two are tied: the switch
    /// has no `default`, so a colour that is added there does not compile here until
    /// it has a case, and is never silently none on a phone.
    init(_ shared: ZuttoClient.WorkspaceColor) {
        switch shared {
        case .red: self = .red
        case .orange: self = .orange
        case .yellow: self = .yellow
        case .green: self = .green
        case .blue: self = .blue
        case .purple: self = .purple
        case .pink: self = .pink
        case .gray: self = .gray
        }
    }
}
