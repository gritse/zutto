//
//  PreviewFirstPictureTests.swift
//  ZuttoEngineTests
//

import Foundation
import Testing
@testable import ZuttoEngine

/// The first picture of a made-up store is what the engine comes to by itself. A
/// made-up store is told its played machines' first answers as it is made, and its
/// own handlers then meet the machines and say what they find. If that were another
/// thing, a preview would show what the app never shows, or change a moment after
/// it was drawn.
///
/// So, for every scene and for a machine at every standing: nothing a screen can
/// read changes from the first picture on, while the handlers settle and through the
/// waits behind them, and the state and what carries it out agree in the end.
///
/// One at a time: a made-up store's handlers settle over many turns of the main
/// actor, and many of them at once would keep it from the tests that wait by the
/// system's time.
@MainActor
@Suite(.serialized)
struct PreviewFirstPictureTests {
    /// Follows a store from its first picture until its machines are settled and
    /// the waits of the first two minutes are over, and says every change of what a
    /// screen can read.
    private static func changes(of store: ZuttoStore) async -> [String] {
        var last = picture(of: store)
        var changes: [String] = []

        store.afterSend = { [weak store] in
            guard let store else {
                return
            }

            let now = picture(of: store)

            if now != last {
                changes += difference(from: last, to: now)
                last = now
            }
        }

        await store.director?.settle()

        // What is tried again by itself is tried, and a machine that was held back
        // is not any more.
        for time in [Duration.seconds(1), .seconds(5), .seconds(120)] {
            store.director?.pass(time)
            await store.director?.settle()
        }

        store.afterSend = {}

        return changes
    }

    @Test(arguments: PreviewScene.allCases)
    func aScenesFirstPictureStays(_ scene: PreviewScene) async {
        let store = ZuttoStore.preview(scene)
        let changes = await Self.changes(of: store)

        #expect(changes == [], "\(scene) changed after its first picture")
        #expect(store.disagreements == [], "\(scene)")
    }

    /// Every standing a made-up machine can be given, with a list and without one.
    private nonisolated static let standings: [Standing] = [.connected, .updating]
        + ConnectionStage.allCases.map(Standing.connecting)
        + Trouble.Kind.allCases.map { .troubled(Trouble($0)) }
        + [.troubled(Trouble(.noAnswer, at: .login)), .troubled(Trouble(.agentFailed, said: "no such catalog"))]

    private nonisolated static let items: [PreviewItem] = [
        .workspace("Storefront", tabs: [PreviewTab("claude", signal: .needsYou, since: .seconds(60), runsClaudeCode: true), PreviewTab("zsh")]),
    ]

    /// Whether a machine shows the standing it was given: the same kind of trouble
    /// at the same stage where one was said, or the same standing. What the engine
    /// never says shows as `PreviewMachine` says it does.
    private static func isReached(_ wanted: Standing, by shown: Standing?, on system: MachineSystem) -> Bool {
        switch (wanted, shown) {
        case (.connecting(.hostKey), _), (.connecting(.login), _):
            return shown == .connecting(.reaching)

        case (.troubled(let wanted), .troubled(let shown)):
            if wanted.kind == .agentNotRunning, system == .linux {
                return shown.kind == .agentFailed
            }

            return shown.kind == wanted.kind && (wanted.kind != .noAnswer || shown.stage == wanted.stage) && (wanted.said == nil || shown.said == wanted.said)

        default:
            return shown == wanted
        }
    }

    @Test(arguments: standings, [MachineSystem.linux, .mac])
    func aMachinesFirstPictureStays(_ standing: Standing, on system: MachineSystem) async {
        for items in [Self.items, nil] {
            let store = ZuttoStore.preview([PreviewMachine("Workshop", system: system, standing: standing, items: items)])

            #expect(Self.isReached(standing, by: store.machines.first?.standing, on: system), "\(standing) on \(system) shows \(String(describing: store.machines.first?.standing))")
            #expect((store.machines.first?.items == nil) == (items == nil && standing != .connected && standing != .updating))

            let changes = await Self.changes(of: store)

            #expect(changes == [], "\(standing) on \(system), \(items == nil ? "without" : "with") a list, changed after its first picture")
            #expect(store.disagreements == [], "\(standing) on \(system)")
        }
    }

    /// The same once more, many times and all at once, so that the turns of the
    /// handlers fall differently.
    @Test
    func theFirstPictureStaysUnderLoad() async {
        let rounds = (0..<40).map { round in
            let scene = PreviewScene.allCases[round % PreviewScene.allCases.count]

            return Task { @MainActor in
                let store = ZuttoStore.preview(scene)

                return await Self.changes(of: store).map { "\(scene): \($0)" }
            }
        }

        for round in rounds {
            #expect(await round.value == [])
        }
    }
}
