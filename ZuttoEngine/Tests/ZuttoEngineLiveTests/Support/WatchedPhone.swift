//
//  WatchedPhone.swift
//  ZuttoEngineLiveTests
//

#if os(macOS)
import Foundation
import Testing
@testable import ZuttoClient
@testable import ZuttoEngine
@testable import ZuttoProtocol

/// A phone whose person wants to be told of everything, and a machine with a real agent and two
/// tabs, whose programs report what the test says. The agent's first half a minute, in which it
/// tells nobody anything, is over.
@MainActor
final class WatchedPhone {
    let made: RealAgent
    let door: TestDoor

    /// The network between the two, which can fail.
    let network: TestNetwork

    private let terminals = HeadlessTerminals()

    var store: ZuttoStore {
        made.store
    }

    /// Each session takes the next free number, and reports what is written into its file.
    private static let reporting = """
        #!/bin/sh
        folder=$(dirname "$0")
        n=1
        while ! mkdir "$folder/says-$n" 2> /dev/null; do n=$((n + 1)); done

        printf '\\033]7501;state=working:app=claude-code\\007'

        while true; do
            if [ -s "$folder/says-$n/state" ]; then
                state=$(cat "$folder/says-$n/state")
                rm "$folder/says-$n/state"
                printf '\\033]7501;state=%s:app=claude-code\\007' "$state"
            fi
            sleep 0.05
        done

        """

    init() async throws {
        door = try await TestDoor()
        made = try await RealAgent(sessions: Self.reporting, messages: door.messages)
        network = try TestNetwork(before: made.sshd)

        let started = ContinuousClock.now

        try await made.connect(behind: network)
        store.turnNotifications(on: true)
        store.notify(ofFailed: true, ofFinished: true)
        #expect(await made.eventually { self.store.notifications.machines.map(\.state) == [.on] })

        let other = try await made.anotherZutto()
        let workspace = UUID().uuidString

        other.channel.send(.create(id: 1, CatalogWorkspace(id: workspace, number: 1, name: "Work", icon: "hammer", color: "blue")))

        for number in 1 ... 2 {
            other.channel.send(.create(id: 1 + number, session: UUID().uuidString, in: workspace, name: "tab \(number)"))
            #expect(await made.eventually { self.states == Array(repeating: "working", count: number) })
        }

        other.channel.disconnect()
        try await waitOutTheStart(since: started)
    }

    /// An agent that just started tells nobody anything for half a minute.
    func waitOutTheStart(since started: ContinuousClock.Instant) async throws {
        try await Task.sleep(until: started + .seconds(32), clock: .continuous)
    }

    /// What the programs report, as the app has it.
    var states: [String] {
        store.state.catalog?.machines[made.machine.id.catalog]?.statuses.values.flatMap { $0.map(\.state) } ?? []
    }

    func tab(_ number: Int, on machine: Machine? = nil) throws -> WorkspaceTab.ID {
        let tabs = (machine ?? made.machine).workspaces?.first?.tabs ?? []

        return try #require(tabs.first { $0.label == "tab \(number)" }).id
    }

    // MARK: What the person does

    /// Opens a tab, and looks at it: for as long as it takes to have seen it, and to say so.
    func open(_ number: Int, on machine: Machine? = nil) async throws {
        let id = try await glance(at: number, on: machine)

        #expect(await made.eventually { self.store.state.lookedAt == id })
        try await Task.sleep(for: .milliseconds(300))
    }

    /// Opens a tab, which is on the screen then, and no more.
    @discardableResult
    func glance(at number: Int, on machine: Machine? = nil) async throws -> WorkspaceTab.ID {
        let id = try tab(number, on: machine)

        store.terminal(for: id).appeared(in: 1, shownBy: terminals)
        #expect(await made.eventually { self.store.state.watched == id })

        return id
    }

    /// Whether the cards of the tabs lie over the open tab.
    func showsCards(_ shows: Bool) throws {
        let id = try #require(store.state.tab.open?.id)

        store.terminal(for: id).hid(in: 1, shows)
    }

    @discardableResult
    func leave() -> ContinuousClock.Instant {
        store.resignedActive()
        store.enteredBackground()

        return .now
    }

    func comeBack() async {
        store.becameActive()
        #expect(await made.eventually { self.store.state.lookedAt != nil })
    }

    /// The connection is gone at once, and no other can be made: as when the app is killed.
    func isCut() throws -> ContinuousClock.Instant {
        try network.become("refuse")
        try network.become("cut")

        return .now
    }

    /// The same machine once more, reached past the network.
    func addASecondName() async throws -> Machine {
        var draft = MachineDraft()

        draft.name = "The same machine"
        draft.host = "127.0.0.1"
        draft.port = String(made.sshd.port)
        draft.user = made.sshd.user
        draft.system = .linux

        let id = try #require(store.addAndSave(draft))
        let machine = try #require(store.machine(id))

        #expect(await made.eventually { machine.hostKeyQuestion != nil })
        store.trust(try #require(machine.hostKeyQuestion))
        #expect(await made.eventually { machine.standing == .connected && machine.sameAs == self.made.machine.id })

        // Both told the agent what they have to say.
        try await Task.sleep(for: .seconds(1))

        return machine
    }

    /// Which number the session of the open tab took, after the sessions were started again:
    /// each of the two new ones is asked, by a state that is no reason to tell anybody anything.
    func numberOfTheOpenTab() async throws -> Int {
        let session = try #require(store.state.tab.open?.id.session)

        for number in 3 ... 4 {
            try await report("idle", in: number)

            let says = store.state.catalog?.machines[made.machine.id.catalog]?.statuses[session]?.first?.state

            try await report("working", in: number)

            if says == "idle" {
                return number
            }
        }

        throw TestSSHD.Failure(what: "no session is the open tab's")
    }

    // MARK: What the programs do

    /// A tab's program says this from now on. Its script looks 20 times a second.
    @discardableResult
    func report(_ state: String, in number: Int, isHeard: Bool = true) async throws -> ContinuousClock.Instant {
        let before = states.count { $0 == state }
        let said = ContinuousClock.now

        try Data(state.utf8).write(to: made.folder.appending(path: "says-\(number)/state"), options: .atomic)

        if isHeard {
            #expect(await made.eventually { self.states.count { $0 == state } == before + 1 })

            // The app's word about it is on its way.
            try await Task.sleep(for: .milliseconds(500))
        }

        return said
    }

    // MARK: What comes of it

    /// Nothing is sent for so long from now on.
    func staysQuiet(for time: Duration, _ what: String, sourceLocation: SourceLocation = #_sourceLocation) async throws {
        let before = door.knocks.count

        try await Task.sleep(for: time)
        print("TOLD \(what): \(door.knocks.count == before ? "nothing" : "something") in \(time)")
        #expect(door.knocks.count == before, "\(what)", sourceLocation: sourceLocation)
    }

    /// Something is sent once, so many seconds after a moment.
    func isTold(_ after: ClosedRange<Double>, since moment: ContinuousClock.Instant, _ what: String, sourceLocation: SourceLocation = #_sourceLocation) async throws {
        let before = door.knocks.count { $0 < moment }
        let limit = Duration.seconds(after.upperBound + 3) - (.now - moment)
        let came = await made.eventually(within: limit) { self.door.knocks.count > before }

        guard came else {
            print("TOLD \(what): never")
            Issue.record("\(what): never told", sourceLocation: sourceLocation)

            return
        }

        let seconds = (door.knocks[before] - moment) / .seconds(1)

        print("TOLD \(what): after \(String(format: "%.1f", seconds)) s")
        #expect(after.contains(seconds), "\(what)", sourceLocation: sourceLocation)

        // One try knocks twice within a few milliseconds, as `URLSession` does at a door that
        // closes, and the next one comes after 5 seconds: anything between is another message.
        try await Task.sleep(for: .seconds(3))

        let tries = door.knocks[before...]

        #expect(tries.count <= 2 && tries.allSatisfy { $0 - tries[before] < .milliseconds(500) }, "\(what): told twice", sourceLocation: sourceLocation)
    }

    /// How many phones the agent has written down.
    func phonesOfTheAgent() throws -> Int {
        struct File: Decodable {
            struct Phone: Decodable {}

            let phones: [Phone]
        }

        return try JSONDecoder().decode(File.self, from: Data(contentsOf: made.folder.appending(path: "catalog/push.json"))).phones.count
    }

    func end() async {
        await made.end()
    }
}
#endif
