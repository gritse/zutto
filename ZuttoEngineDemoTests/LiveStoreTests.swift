//
//  LiveStoreTests.swift
//  ZuttoEngineDemoTests
//

import Testing
import ZuttoEngine
import ZuttoTerminal

/// The store the test app runs with, in the test app: with its own folder and its own
/// keychain.
@MainActor
struct LiveStoreTests {
    @Test func theLiveStoreHasItsKeyFromTheKeychainOrMadeAndKeptOne() async {
        #expect(ZuttoStore.live.storage == .ready)

        // The keychain is asked behind the store's making, away from the main actor.
        for _ in 0..<500 where ZuttoStore.live.phoneKey == .making {
            try? await Task.sleep(for: .milliseconds(10))
        }

        guard case .ready(let line) = ZuttoStore.live.phoneKey else {
            Issue.record("the key is \(ZuttoStore.live.phoneKey)")

            return
        }

        #expect(line.hasPrefix("ecdsa-sha2-nistp256 AAAA"))
        #expect(line.contains(" Zutto on "))
    }
}
