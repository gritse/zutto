//
//  PreviewDirectorTests.swift
//  ZuttoEngineTests
//

import Foundation
import Observation
import Testing
@testable import ZuttoEngine

/// The director of a made-up store makes things happen on the played machines, and
/// the store finds out as the real one does: a tab begins to need the person, a
/// machine goes and comes back, another Zutto opens, shows and closes a tab, a shell
/// ends, and time passes.
///
/// One at a time: a made-up store's handlers settle over many turns of the main
/// actor, and many of them at once would keep it from the tests that wait by the
/// system's time.
@MainActor
@Suite(.serialized)
struct PreviewDirectorTests {
    private let store = ZuttoStore.preview()

    private var director: PreviewDirector {
        get throws {
            try #require(store.director)
        }
    }

    private var storefront: Workspace {
        get throws {
            try #require(store.machines.first?.workspaces?.first)
        }
    }

    /// Observation tells from whichever thread the change is made on; here that is the main actor.
    private nonisolated final class Told: @unchecked Sendable {
        var value = false
    }

    /// Whether whoever reads `read` is told of what `change` does.
    private func isTold(of change: () async -> Void, reading read: () -> Void) async -> Bool {
        let told = Told()

        withObservationTracking(read) {
            told.value = true
        }

        await change()

        return told.value
    }

    private static func kind(of machine: Machine?) -> Trouble.Kind? {
        if case .troubled(let trouble) = machine?.standing {
            return trouble.kind
        }

        return nil
    }

    @Test
    func aTabBeginsToNeedThePerson() async throws {
        let director = try director
        let workspace = try storefront
        let tab = try #require(workspace.tabs.last)

        #expect(tab.signal == nil)

        director.set(.needsYou, of: tab.id)
        await director.settle()

        #expect(tab.signal == .needsYou)
        #expect(tab.signalSince != nil)
        #expect(store.counts[.needsYou] == 2)
        #expect(store.tabsWithNews.filter { $0.signal == .needsYou }.count == 2)

        director.set(nil, of: tab.id)
        await director.settle()

        #expect(tab.signal == nil)
        #expect(store.counts[.needsYou] == 1)
    }

    /// A changed dot tells whoever read that tab's signal, and nobody else: not
    /// the readers of another tab, of the tab's own label, of its workspace's
    /// tabs, or of the machines. As in the real store.
    @Test
    func aChangedDotTellsOneTabsReadersAndNobodyElse() async throws {
        let director = try director
        let workspace = try storefront
        let tab = try #require(workspace.tabs.first)
        let other = try #require(workspace.tabs.last)
        let machine = try #require(store.machines.first)

        await director.settle()

        func change() async {
            director.set(.working, of: tab.id)
            await director.settle()
        }

        func restore() async {
            director.set(.needsYou, of: tab.id)
            await director.settle()
        }

        #expect(await isTold(of: change) { _ = tab.signal })
        await restore()

        #expect(await isTold(of: change) { _ = other.signal } == false)
        await restore()

        #expect(await isTold(of: change) { _ = tab.label } == false)
        await restore()

        #expect(await isTold(of: change) { _ = workspace.tabs } == false)
        await restore()

        #expect(await isTold(of: change) { _ = machine.items } == false)
        await restore()

        #expect(await isTold(of: change) { _ = store.machines } == false)
        await restore()

        #expect(await isTold(of: change) { _ = machine.standing } == false)
        await restore()

        // The sums it changes do tell.
        #expect(await isTold(of: change) { _ = workspace.signal })
    }

    @Test
    func aMachineGoesAndComesBack() async throws {
        let director = try director
        let machine = try #require(store.machines.first)

        await director.settle()
        director.set(.troubled(Trouble(.noAnswer)), of: machine.id)

        #expect(await eventually { Self.kind(of: machine) == .noAnswer })
        #expect(!machine.takesChanges)
        #expect(machine.items?.isEmpty == false)
        #expect(store.counts.tabs == 0)

        director.set(.connected, of: machine.id)

        #expect(await eventually { machine.standing == .connected })
        #expect(machine.takesChanges)
        #expect(store.counts.tabs == 9)

        await director.settle()

        #expect(store.disagreements == [])
    }

    @Test
    func aMachinesZuttoIsUpdatedAndAnswersAgain() async throws {
        let director = try director
        let machine = try #require(store.machines.first)

        await director.settle()
        director.set(.updating, of: machine.id)

        #expect(await eventually { machine.standing == .updating })

        director.set(.connected, of: machine.id)

        #expect(await eventually { machine.standing == .connected })
    }

    @Test
    func aTroubledMachineIsSetToEachKind() async throws {
        let director = try director
        let machine = try #require(store.machines.first)

        await director.settle()

        for kind in [Trouble.Kind.loginRefused, .agentMissing, .offline, .agentTooOld, .hostKeyChanged, .tooManySessions] {
            director.set(.troubled(Trouble(kind)), of: machine.id)

            #expect(await eventually { Self.kind(of: machine) == kind }, "\(kind): the machine stands as \(machine.standing)")
        }

        director.set(.connected, of: machine.id)

        #expect(await eventually { machine.standing == .connected })
    }

    @Test
    func anotherZuttoOpensAndClosesATab() async throws {
        let director = try director
        let workspace = try storefront

        await director.settle()

        let id = try #require(director.openTab(in: workspace.id, called: "logs"))

        await director.settle()

        #expect(workspace.tabs.last?.id == id)
        #expect(store.tab(id)?.label == "logs")
        #expect(store.tab(id)?.running == .prompt)

        director.close(id)
        await director.settle()

        #expect(store.tab(id) == nil)
        #expect(workspace.tabs.count == 3)
    }

    @Test
    func aTabsShellEnds() async throws {
        let director = try director
        let tab = try #require(try storefront.tabs.last)

        await director.settle()
        director.end(tab.id)
        await director.settle()

        #expect(tab.phase == .ended(.shellEnded))
    }

    /// A store that is only looked at does no work: once its machines are
    /// settled, an hour passes with nothing asked of a machine and no wait begun
    /// but those that a passing hour ends once.
    @Test(arguments: [PreviewScene.everyday, .troubles, .crowded])
    func aStoreThatIsOnlyLookedAtDoesNoWork(_ scene: PreviewScene) async throws {
        let store = ZuttoStore.preview(scene)
        let director = try #require(store.director)
        let world = director.world

        await director.settle()

        // What the first minutes hold: each machine that is tried again by itself
        // is tried once, and waits; a link that nobody rides rests.
        director.pass(.seconds(300))
        await director.settle()

        let asked = world.ssh.asked
        let waits = world.timing.waits
        let activity = world.activity

        for _ in 0..<12 {
            director.pass(.seconds(300))
            await director.settle()
        }

        #expect(world.ssh.asked == asked, "\(scene): machines were asked for a login while nothing happened")
        #expect(world.timing.waits == waits, "\(scene): waits were begun in an hour of nothing, of \(Set(world.timing.begun.dropFirst(waits)))")
        #expect(world.activity == activity, "\(scene): the played machines and the store went on talking")
    }
}
