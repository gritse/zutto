//
//  SendTimeTests.swift
//  ZuttoEngineTests
//

import Foundation
import Testing
@testable import ZuttoClient
@testable import ZuttoEngine
@testable import ZuttoProtocol

/// The time of one `send` with ten machines of thirty tabs each: an action that
/// changes one tab's dot, through the reducer and the writing of the objects. What
/// is shown of a machine is kept and made again only when what it is made from
/// changed, so the time is that of one machine, not of ten. The run says the times;
/// the test holds only that the memo is what makes the difference, and that the
/// objects say what the state says after each.
@MainActor
struct SendTimeTests {
    private static let machines = 10
    private static let tabs = 30

    /// How often each step is taken: 400 times, or as often as `ZUTTO_SEND_TIME_RUNS`
    /// says, for a measurement that is to be quoted.
    private static var runs: Int {
        ProcessInfo.processInfo.environment["ZUTTO_SEND_TIME_RUNS"].flatMap(Int.init).map { max($0, 5) } ?? 400
    }

    /// The time of a step that is taken again and again, in rounds between which the
    /// other tests have the main actor: they wait for what happens by the system's
    /// time, and a test that kept the actor for seconds would fail them. What they do
    /// meanwhile is not measured.
    private static func time(_ runs: Int, _ step: (Int) -> Void) async -> Duration {
        let clock = ContinuousClock()
        var time = Duration.zero
        var run = 0

        while run < runs {
            let round = min(run + 5, runs)

            time += clock.measure {
                for one in run..<round {
                    step(one)
                }
            }

            run = round
            await Task.yield()
        }

        return time
    }

    private static func session(_ number: Int) -> String {
        Listing.id("50", number)
    }

    /// A catalog of six workspaces of five tabs each, two of them in a folder, every
    /// tab with a status, a title and what runs in it.
    private static func snapshot(of machine: Int) -> [CatalogEvent] {
        let workspaces = (1...6).map { CatalogWorkspace(id: Listing.id("A0", $0), number: $0, name: $0 % 2 == 0 ? "Workspace \($0)" : nil, folder: $0 > 4 ? Listing.id("F0", 1) : nil) }

        let sessions = (1...tabs).map { number in
            CatalogSession(id: session(number), socket: "/tmp/zutto/\(session(number))", workspace: Listing.id("A0", (number - 1) / 5 + 1), directory: "/home/me/project-\(number)")
        }

        let catalog = Catalog(
            id: Listing.id("CA", machine), revision: 1, workspaces: workspaces, sessions: sessions,
            folders: [CatalogFolder(id: Listing.id("F0", 1), name: "Folder")]
        )

        let statuses = Dictionary(uniqueKeysWithValues: (1...tabs).map { number in
            (session(number), [CatalogProgramStatus(id: "", state: ["idle", "working", "done", "blocked", "error"][number % 5], app: "claude-code", entered: ["idle": 1_798_113_000_000 + number])])
        })

        let titles = Dictionary(uniqueKeysWithValues: (1...tabs).map { (session($0), "a title of tab \($0)") })

        let facts = Dictionary(uniqueKeysWithValues: (1...tabs).map { number in
            (session(number), CatalogFacts(directory: "/home/me/project-\(number)", executable: "/opt/bin/claude", pid: Int32(number), atPrompt: false))
        })

        return [.snapshot(catalog, statuses: statuses, titles: titles), .facts(facts)]
    }

    @Test func oneSendWithTenMachinesOfThirtyTabs() async throws {
        let bench = Bench()
        let store = await bench.store()
        var ids: [Machine.ID] = []

        for machine in 1...Self.machines {
            let id = try #require(store.addAndSave(.sample("Machine \(machine)", host: "machine-\(machine).example")))

            ids.append(id)

            for event in Self.snapshot(of: machine) {
                store.send(.catalog(.told(id.catalog, event)))
            }
        }

        #expect(store.machines.count == Self.machines)
        #expect(store.machines.allSatisfy { $0.counts.tabs == Self.tabs && $0.workspaces?.count == 6 })

        let machine = ids[4]
        let tab = try #require(store.tab(WorkspaceTab.ID(machine: machine, session: Self.session(17))))
        let states = ["working", "blocked", "done", "error", "idle"]
        let signals: [ZuttoEngine.TabSignal] = [.working, .needsYou, .finished, .failed, .idle]
        let runs = Self.runs

        // One program reports another state: one dot, and the sums above it.
        let sending = await Self.time(runs) { run in
            store.send(.catalog(.told(machine.catalog, .status([Self.session(17): [CatalogProgramStatus(id: "", state: states[run % states.count], app: "claude-code")]]))))
        }

        #expect(tab.signal == signals[(runs - 1) % states.count])

        // What that costs without the memo: everything that is shown made anew, for every machine.
        let state = store.state

        let making = await Self.time(runs) { _ in
            var maker = ShownMaker()

            _ = maker.make(state)
        }

        // And with it, when nothing changed at all.
        var maker = ShownMaker()

        _ = maker.make(state)

        let remembering = await Self.time(runs) { _ in
            _ = maker.make(state)
        }

        // The reducer's part of a send, without anything shown.
        var reduced = store.state

        let reducing = await Self.time(runs) { run in
            _ = mobileReduce(state: &reduced, action: .catalog(.told(machine.catalog, .status([Self.session(17): [CatalogProgramStatus(id: "", state: states[run % states.count], app: "claude-code")]]))))
        }

        func each(_ time: Duration) -> String {
            String(format: "%.1f µs", Double(time.components.attoseconds) / 1e12 / Double(runs) + Double(time.components.seconds) * 1e6 / Double(runs))
        }

        print("""
            SEND TIME, ten machines of thirty tabs, \(runs) runs each:
              one send that changes one dot: \(each(sending))
              of it, the reducer: \(each(reducing))
              making what is shown anew for all ten machines, as without the memo: \(each(making))
              making it with the memo, nothing changed: \(each(remembering))
            """)

        #expect(remembering < making)
        #expect(sending < making + reducing)
    }
}
