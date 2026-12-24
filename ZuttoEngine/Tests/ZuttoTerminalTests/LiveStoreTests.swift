//
//  LiveStoreTests.swift
//  ZuttoTerminalTests
//

#if os(iOS)

import Testing
@testable import ZuttoEngine
import ZuttoTerminal

/// The store an app runs with. Tests of a package run in no app, and so without a
/// keychain: what the store does with one is tested in the test app
/// (`ZuttoEngineDemoTests`).
@MainActor
struct LiveStoreTests {
    @Test func theLiveStoreIsOneObject() {
        #expect(ZuttoStore.live === ZuttoStore.live)
    }

    @Test func theLiveStoreHasReadItsFilesWhenItIsMade() {
        #expect(ZuttoStore.live.storage == .ready)
        #expect(ZuttoStore.live.machines.isEmpty)
    }

    /// Seen in the Simulator of iOS 27.3: the keychain refuses a process that is no
    /// app, which is neither "there is no key" nor a key of no use. So, once the
    /// keychain answered, the key is not called unusable, and where it was refused
    /// none was made.
    @Test func aKeychainThatRefusesIsNoReasonToCallTheKeyUnusable() async {
        await ZuttoStore.live.whenTheKeychainIsQuiet()

        #expect(ZuttoStore.live.phoneKey != .unusable)
        #expect(ZuttoStore.live.state.machines.isReadingKey == false)
    }
}

#endif
