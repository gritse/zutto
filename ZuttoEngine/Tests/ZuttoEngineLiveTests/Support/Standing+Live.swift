//
//  Standing+Live.swift
//  ZuttoEngineLiveTests
//

#if os(macOS)
@testable import ZuttoEngine

extension Standing {
    /// A machine that took the login and has no Zutto, as the tests' own server: it
    /// was reached, showed the host key that is trusted and took this phone's key
    /// for the user, and that nothing answers there for Zutto is where it stands.
    nonisolated static let loggedInWithoutZutto = Standing.troubled(Trouble(.agentMissing))
}
#endif
