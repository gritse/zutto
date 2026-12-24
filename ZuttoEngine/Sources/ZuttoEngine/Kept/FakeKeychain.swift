//
//  FakeKeychain.swift
//  ZuttoEngine
//

internal import Foundation
internal import Synchronization

/// A keychain in memory, which is closed or keeps nothing when a test says so.
nonisolated final class FakeKeychain: KeychainKeeping {
    private struct Play {
        var items: [KeychainItem: Data]
        var isClosed = false
        var failsToWrite = false
    }

    private let play: Mutex<Play>

    init(_ items: [KeychainItem: Data] = [:]) {
        play = Mutex(Play(items: items))
    }

    var items: [KeychainItem: Data] {
        get { play.withLock { $0.items } }
        set { play.withLock { $0.items = newValue } }
    }

    /// Whether it hands nothing out and keeps nothing, as while the phone is locked.
    var isClosed: Bool {
        get { play.withLock { $0.isClosed } }
        set { play.withLock { $0.isClosed = newValue } }
    }

    /// Whether it keeps nothing new.
    var failsToWrite: Bool {
        get { play.withLock { $0.failsToWrite } }
        set { play.withLock { $0.failsToWrite = newValue } }
    }

    func read(_ item: KeychainItem) async -> Kept<Data> {
        play.withLock { play in
            guard !play.isClosed else {
                return .closed
            }

            return play.items[item].map(Kept.found) ?? .missing
        }
    }

    func write(_ data: Data, as item: KeychainItem) async -> Bool {
        play.withLock { play in
            guard !play.isClosed, !play.failsToWrite else {
                return false
            }

            play.items[item] = data

            return true
        }
    }
}
