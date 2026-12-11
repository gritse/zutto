//
//  SessionServerWatcherColorsTests.swift
//  ZuttoTests
//

import Testing
@testable import ZuttoRelay
@testable import ZuttoRelayTestSupport

/// The colors a watcher tells a session (`WireFeature.watch`), as Zutto Agent tells
/// those of the Zutto on its Mac: taken while no window is there, and only when they
/// are other ones; kept while a window is there, whose colors count, and taken once
/// it is gone. One server over pipes in memory (`SessionServerColorsHost`).
@Suite(.serialized)
@MainActor
struct SessionServerWatcherColorsTests {
    private typealias Host = SessionServerColorsHost

    /// While no window is there, a watcher's colors are taken: a program that asked
    /// is told of each change, and is answered with them; the same colors again are
    /// no change, and tell it nothing.
    @Test func watchersColorsAreTakenWhileNoWindowIsThere() async throws {
        let hosted = await Host.started()

        defer {
            hosted.session.close()
        }

        let watcher = await hosted.greet(.watcher)
        let before = hosted.written.count

        watcher.send(.restyle(.sample))
        await waitUntil { hosted.written(after: before).contains(Host.dark) }

        watcher.send(.restyle(.lightSample))
        await waitUntil { hosted.written(after: before).contains(Host.light) }

        // The same colors again, then a question: only its answer follows.
        watcher.send(.restyle(.lightSample))
        await hosted.letGo(of: watcher)

        #expect(await hosted.ask(after: before) == Host.dark + Host.light + Host.light)
    }

    /// While a window is there, its colors count: a watcher's are kept, and the
    /// watcher goes on. Once the window is gone with none in its place, they are
    /// taken, and the program is told.
    @Test func watchersColorsAreTakenOnceTheWindowIsGone() async throws {
        let hosted = await Host.started()

        defer {
            hosted.session.close()
        }

        let window = await hosted.greet(.current)
        let watcher = await hosted.greet(.watcher)
        let greeted = hosted.written.count

        // The window's colors are news to the program: no window's terminal shows
        // the tab, so the session tells it.
        window.send(.restyle(.sample))
        await waitUntil { hosted.written(after: greeted).contains(Host.dark) }

        let before = hosted.written.count

        watcher.send(.restyle(.lightSample))
        await hosted.letGo(of: watcher)

        #expect(await hosted.ask(after: before) == Host.dark)
        #expect(!window.hasEnded)

        let asked = hosted.written.count

        await hosted.letGo(of: window)
        await waitUntil { hosted.written(after: asked).contains(Host.light) }

        #expect(hosted.written(after: asked) == Host.light)
    }

    /// A window that comes after a watcher's colors has its own taken: the last
    /// colors are the window's.
    @Test func windowThatComesAfterTheWatchersColorsHasItsOwn() async throws {
        let hosted = await Host.started()

        defer {
            hosted.session.close()
        }

        let watcher = await hosted.greet(.watcher)
        let before = hosted.written.count

        watcher.send(.restyle(.lightSample))
        await hosted.letGo(of: watcher)

        let window = await hosted.greet(.current)

        window.send(.restyle(.sample))
        await waitUntil { hosted.written(after: before).contains(Host.dark) }

        #expect(await hosted.ask(after: before) == Host.light + Host.dark + Host.dark)

        window.send(.close)
    }
}
