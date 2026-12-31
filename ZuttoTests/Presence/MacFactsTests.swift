//
//  MacFactsTests.swift
//  ZuttoTests
//

import Testing
@testable import Zutto
@testable import ZuttoClient
@testable import ZuttoProtocol
@testable import ZuttoRelay
@testable import ZuttoRelayTestSupport

/// What each agent is told of this Mac, and when, as the reducer makes it: no clock, no window and
/// no agent. A window of this Mac's catalog and one of a Mac in the list.
struct MacFactsTests {
    private typealias M = ListedMachineSamples

    private var state = M.both()

    init() {
        // Another catalog than this Mac's, with its own sessions.
        state.catalog.machines[M.mac]?.mirror?.id = "5C0D0000-0000-4000-8000-00000000000B"
        state.macFacts.isWatched = true
        state.isWindowActive = true

        for index in state.workspaces.indices {
            for tab in state.workspaces[index].tabs.indices {
                state.workspaces[index].tabs[tab].relay?.phase = .attached
            }
        }
    }

    // MARK: Helpers

    /// A look at a second, with the last input at another.
    private static func look(_ at: Double, input: Double?, isDark: Bool = false, isForAll: Bool = false) -> PresenceLook {
        PresenceLook(at: .seconds(at), lastInput: input.map { .seconds($0) }, areScreensDark: isDark, isForAll: isForAll)
    }

    /// Everything that is said by an action, by machine.
    private mutating func said(_ action: WorkspacesAction) -> [CatalogMachine: CatalogClient] {
        var said: [CatalogMachine: CatalogClient] = [:]

        for case .catalog(.send(let machine, let request)) in workspacesReduce(state: &state, action: action) where request.ask == CatalogRequest.clientWord {
            #expect(said[machine] == nil)
            said[machine] = request.client
        }

        return said
    }

    private mutating func looked(_ look: PresenceLook) -> [CatalogMachine: CatalogClient] {
        said(.presence(.looked(look)))
    }

    private mutating func isLookAskedFor(by action: WorkspacesAction) -> Bool {
        workspacesReduce(state: &state, action: action).contains(.presence(.look(after: .zero)))
    }

    /// An agent's event with a mark, which came at a second.
    private mutating func hear(_ mark: String, from machine: CatalogMachine = .thisMac, at second: Double) {
        var event = CatalogEvent.status([:])

        event.mark = mark
        #expect(workspacesReduce(state: &state, action: .catalog(.told(machine, event))).contains(.presence(.timeMarks)))
        workspacesReduce(state: &state, action: .presence(.marksCame(at: .seconds(second))))
    }

    private var sessions: [String] {
        state.selectedWorkspace.map { workspace in workspace.shownTabs.compactMap(workspace.session(of:)) } ?? []
    }

    // MARK: What is said

    @Test mutating func eachAgentHearsTheFactsAndWhatOfItsMachineCanBeRead() throws {
        #expect(!sessions.isEmpty)

        let words = looked(Self.look(100, input: 87.5, isForAll: true))
        let own = try #require(words[.thisMac])
        let other = try #require(words[M.mac])

        #expect(own.app == ThisZutto.id)
        #expect(own.kind == "mac")
        #expect(own.facts == ["idle": .secondsAgo(13), "front": .flag(true), "dark": .flag(false)])
        #expect(own.visible == sessions)
        #expect(own.away == nil)
        #expect(other.facts == own.facts)
        #expect(other.visible.isEmpty)
    }

    /// An input of days ago is as long ago as can be said.
    @Test mutating func idleHasItsLimits() {
        #expect(looked(Self.look(500_000, input: 0, isForAll: true))[.thisMac]?.facts["idle"] == .secondsAgo(86_400))
        #expect(looked(Self.look(500_000, input: 500_000, isForAll: true))[.thisMac]?.facts["idle"] == .secondsAgo(0))
    }

    /// Whether a tab can be read is one thing, and whether the window is in front another.
    @Test mutating func tabThatCanBeReadIsSaidAlsoWhenAnotherWindowIsInFront() {
        state.isWindowActive = false

        let behind = looked(Self.look(100, input: 100, isForAll: true))[.thisMac]

        #expect(behind?.facts["front"] == .flag(false))
        #expect(behind?.visible == sessions)

        state.isWindowCovered = true
        #expect(looked(Self.look(200, input: 200, isForAll: true))[.thisMac]?.visible.isEmpty == true)
        state.isWindowCovered = false
        state.isWindowMinimized = true
        #expect(looked(Self.look(300, input: 300, isForAll: true))[.thisMac]?.visible.isEmpty == true)
    }

    /// Nor can one be read whose terminal is not connected.
    @Test mutating func tabWithoutItsTerminalCannotBeRead() throws {
        let tab = try #require(state.focusedTab)

        for phase in [TabRelayPhase.unattached, .reconnecting(hasView: true), .rejoining] {
            let workspace = try #require(state.workspaces.firstIndex(id: tab.workspace))

            state.workspaces[workspace].tabs[id: tab]?.relay?.phase = phase
            #expect(!state.shownToAgent(of: .thisMac).visible.contains(sessions[0]), "\(phase)")
        }
    }

    /// This Mac listed as a machine too: both connections say the same, as the last one speaks
    /// for the app.
    @Test mutating func machineThatIsListedTwiceHearsTheSameTwice() {
        let id = state.catalog.machines[.thisMac]?.mirror?.id ?? ""

        state.catalog.machines[M.mac]?.mirror?.id = id

        let words = looked(Self.look(100, input: 100, isForAll: true))

        #expect(words[.thisMac]?.visible == sessions)
        #expect(words[M.mac] == words[.thisMac])
    }

    // MARK: When it is said

    @Test mutating func whatChangesIsLookedAtAtOnceAndTold() {
        _ = looked(Self.look(100, input: 100, isForAll: true))
        #expect(looked(Self.look(105, input: 105)).isEmpty)

        // Another window comes to the front: all hear it.
        #expect(isLookAskedFor(by: .windowActivityChanged(isActive: false)))
        #expect(!isLookAskedFor(by: .windowKeyChanged(isKey: false)))
        #expect(looked(Self.look(105.1, input: 105)).keys.count == 2)
        #expect(!isLookAskedFor(by: .windowKeyChanged(isKey: true)))

        // The screens go dark, as a look finds.
        #expect(looked(Self.look(106, input: 105, isDark: true)).values.allSatisfy { $0.facts["dark"] == .flag(true) })

        // What can be read concerns the agent it is of alone.
        #expect(isLookAskedFor(by: .windowCovered(true)))
        #expect(looked(Self.look(110, input: 105, isDark: true)).keys.sorted { "\($0)" < "\($1)" } == [.thisMac])
    }

    /// Who goes through their tabs is told of once a second at most, and of the last one always.
    @Test mutating func changesOfWhatCanBeReadWaitASecond() {
        _ = looked(Self.look(100, input: 100, isForAll: true))
        #expect(isLookAskedFor(by: .windowCovered(true)))

        let effects = workspacesReduce(state: &state, action: .presence(.looked(Self.look(100.25, input: 100))))

        #expect(effects == [.presence(.look(after: .milliseconds(750)))])
        // Meanwhile nothing more is asked for.
        #expect(!isLookAskedFor(by: .windowCovered(false)))
        #expect(!isLookAskedFor(by: .windowCovered(true)))
        #expect(looked(Self.look(101, input: 100))[.thisMac]?.visible.isEmpty == true)

        // It is as it was by the time the second is over: there is nothing to say.
        #expect(isLookAskedFor(by: .windowCovered(false)))
        _ = workspacesReduce(state: &state, action: .presence(.looked(Self.look(101.5, input: 100))))
        workspacesReduce(state: &state, action: .windowCovered(true))
        #expect(looked(Self.look(102, input: 100)).isEmpty)
    }

    /// The agent that answers last is told, and the others not again.
    @Test mutating func agentThatAnswersLaterIsToldThen() {
        state.catalog.machines[M.mac]?.phase = .connecting
        #expect(looked(Self.look(100, input: 100, isForAll: true)).keys.count == 1)
        state.catalog.machines[M.mac]?.phase = .ready
        #expect(isLookAskedFor(by: .windowKeyChanged(isKey: true)))
        #expect(Array(looked(Self.look(103, input: 100)).keys) == [M.mac])

        // Over a new connection it is told anew.
        state.catalog.machines[M.mac]?.phase = .connecting
        #expect(!isLookAskedFor(by: .windowKeyChanged(isKey: true)))
        state.catalog.machines[M.mac]?.phase = .ready
        #expect(isLookAskedFor(by: .windowKeyChanged(isKey: true)))
    }

    /// An agent that does not know the word refuses it, and hears it once on a connection.
    @Test mutating func agentThatRefusesIsNotToldAgain() {
        _ = looked(Self.look(100, input: 100, isForAll: true))
        workspacesReduce(state: &state, action: .catalog(.replied(M.mac, .refused(id: CatalogOwnID.client))))
        #expect(Array(looked(Self.look(120, input: 120, isForAll: true)).keys) == [.thisMac])

        // One that could not take a single word is told the next.
        workspacesReduce(state: &state, action: .catalog(.replied(.thisMac, .notApplicable(id: CatalogOwnID.client, "")) ))
        #expect(Array(looked(Self.look(140, input: 140, isForAll: true)).keys) == [.thisMac])

        state.catalog.machines[M.mac]?.phase = .connecting
        workspacesReduce(state: &state, action: .windowKeyChanged(isKey: true))
        state.catalog.machines[M.mac]?.phase = .ready
        #expect(looked(Self.look(160, input: 160, isForAll: true)).keys.count == 2)
    }

    /// Before the Mac sleeps all hear that the app goes; then nothing until somebody touches it,
    /// whatever changes.
    @Test mutating func sleepIsSaidAndThenNothing() {
        _ = looked(Self.look(100, input: 100, isForAll: true))

        let words = said(.presence(.fallingAsleep(Self.look(110, input: 107))))

        #expect(words.keys.count == 2)
        #expect(words.values.allSatisfy { $0.away == "sleep" && $0.facts["idle"] == .secondsAgo(3) })
        #expect(!isLookAskedFor(by: .windowActivityChanged(isActive: false)))
        #expect(looked(Self.look(111, input: nil, isDark: true)).isEmpty)
        #expect(!isLookAskedFor(by: .windowActivityChanged(isActive: true)))
        // Again, as the lid of a Mac that woke by itself: there is nothing new to say.
        #expect(said(.presence(.fallingAsleep(Self.look(120, input: nil)))).isEmpty)
        #expect(looked(Self.look(130, input: 129, isForAll: true)).values.allSatisfy { $0.away == nil })
    }

    // MARK: What was left

    /// What this Mac's agent is told by a look, one word after another.
    private mutating func told(_ look: PresenceLook) -> [CatalogClient] {
        workspacesReduce(state: &state, action: .presence(.looked(look))).compactMap { effect in
            guard case .catalog(.send(.thisMac, let request)) = effect else {
                return nil
            }

            return request.client
        }
    }

    /// A tab finishes, the person types into it and goes on to something else: the agent hears
    /// first that there was an input with the tab on the screen, and then what is shown now.
    @Test mutating func tabThatIsLeftIsSaidAsItWas() {
        hear("r-1", at: 90)
        _ = looked(Self.look(100, input: 100, isForAll: true))
        hear("r-2", at: 103)
        #expect(isLookAskedFor(by: .windowCovered(true)))

        let words = told(Self.look(106, input: 105))

        #expect(words.map(\.visible) == [sessions, []])
        #expect(words.map(\.heard) == Array(repeating: CatalogClient.Heard(now: "r-2", input: "r-2"), count: 2))
        // Once, and what follows is about what is shown now.
        #expect(told(Self.look(107, input: 107)).isEmpty)
        #expect(told(Self.look(126, input: 126, isForAll: true)).map(\.visible) == [[]])
    }

    /// From one tab to another and back within the second is as if nobody had left, and the next
    /// time counts.
    @Test mutating func whoComesBackCanLeaveAgain() {
        _ = looked(Self.look(100, input: 100, isForAll: true))
        #expect(isLookAskedFor(by: .windowCovered(true)))
        _ = workspacesReduce(state: &state, action: .presence(.looked(Self.look(100.25, input: 100))))
        workspacesReduce(state: &state, action: .windowCovered(false))
        #expect(told(Self.look(101, input: 100)).isEmpty)
        hear("r-1", at: 103)
        #expect(isLookAskedFor(by: .windowCovered(true)))
        #expect(told(Self.look(106, input: 105)).map(\.visible) == [sessions, []])
    }

    /// The window is left for another one.
    @Test mutating func windowThatIsLeftIsSaidAsItWas() {
        _ = looked(Self.look(100, input: 100, isForAll: true))
        hear("r-1", at: 103)
        #expect(isLookAskedFor(by: .windowActivityChanged(isActive: false)))
        #expect(told(Self.look(106, input: 105)).map { $0.facts["front"] } == [.flag(true), .flag(false)])
        #expect(isLookAskedFor(by: .windowActivityChanged(isActive: true)))
        // Coming back leaves nothing.
        #expect(told(Self.look(110, input: 109)).map { $0.facts["front"] } == [.flag(true)])
    }

    /// Nothing was heard since the last word, or by the last input: going through tabs is one word.
    @Test mutating func whatWasLeftIsSaidOnlyWhenItSaysSomething() {
        hear("r-1", at: 90)
        _ = looked(Self.look(100, input: 100, isForAll: true))
        #expect(isLookAskedFor(by: .windowCovered(true)))
        #expect(told(Self.look(106, input: 105)).map(\.visible) == [[]])
    }

    /// A tab is left while the word about another change waits for its second: what was so until
    /// then is said at once, and only the rest waits.
    @Test mutating func whatWasLeftWaitsForNoSecond() {
        state.isWindowCovered = true
        _ = looked(Self.look(99, input: 99, isForAll: true))
        #expect(isLookAskedFor(by: .windowCovered(false)))
        #expect(told(Self.look(100, input: 100)).map(\.visible) == [sessions])
        hear("r-1", at: 100.25)
        #expect(isLookAskedFor(by: .windowCovered(true)))

        let effects = workspacesReduce(state: &state, action: .presence(.looked(Self.look(100.5, input: 100.375))))

        #expect(effects.count == 2)
        #expect(effects.last == .presence(.look(after: .milliseconds(500))))
        #expect(!isLookAskedFor(by: .windowKeyChanged(isKey: true)))
        #expect(told(Self.look(101, input: 100.875)).map(\.visible) == [[]])
    }

    // MARK: What it had heard

    /// Something finishes while somebody types. The input that is told is the one from before, or
    /// the one from after, and the mark goes with the input, not with the look.
    @Test mutating func inputHasTheMarkOfItsTime() {
        hear("r-1", at: 90)
        hear("r-2", at: 100)

        // Looked at at 104: the last input was a second before the event, or a second after it.
        let before = looked(Self.look(104, input: 99, isForAll: true))[.thisMac]?.heard
        let after = looked(Self.look(105, input: 101, isForAll: true))[.thisMac]?.heard

        #expect(before == CatalogClient.Heard(now: "r-2", input: "r-1"))
        #expect(after == CatalogClient.Heard(now: "r-2", input: "r-2"))

        // It finishes again, and nobody touches the Mac any more: still the input from before.
        hear("r-3", at: 110)
        #expect(looked(Self.look(160, input: 101, isForAll: true))[.thisMac]?.heard == CatalogClient.Heard(now: "r-3", input: "r-2"))
    }

    /// A machine that connects later: an input from before says nothing of what is there.
    @Test mutating func machineThatConnectsLaterWasNotSeenBefore() {
        hear("r-1", at: 90)
        hear("x-7", from: M.mac, at: 200)

        let words = looked(Self.look(203, input: 199, isForAll: true))

        #expect(words[.thisMac]?.heard == CatalogClient.Heard(now: "r-1", input: "r-1"))
        #expect(words[M.mac]?.heard == CatalogClient.Heard(now: "x-7", input: nil))
        #expect(looked(Self.look(208, input: 205, isForAll: true))[M.mac]?.heard == CatalogClient.Heard(now: "x-7", input: "x-7"))
    }

    /// The connection was lost for a while: what was heard before stays heard, and what happened
    /// meanwhile counts from when it arrived.
    @Test mutating func marksOutliveAConnection() {
        hear("x-1", from: M.mac, at: 100)
        workspacesReduce(state: &state, action: .catalog(.unreachable(M.mac, .connectionEnded)))
        #expect(state.macFacts.said[M.mac] == nil)
        state.catalog.machines[M.mac]?.phase = .ready
        hear("x-9", from: M.mac, at: 300)

        #expect(looked(Self.look(302, input: 250, isForAll: true))[M.mac]?.heard == CatalogClient.Heard(now: "x-9", input: "x-1"))
        state.catalog.machines[M.mac] = nil
        workspacesReduce(state: &state, action: .windowKeyChanged(isKey: true))
        #expect(state.macFacts.marks[M.mac] == nil)
    }

    /// Something finishes while the Mac sleeps or just after it woke, and is heard before anybody
    /// touches it; the last word before the sleep knows nothing of it.
    @Test mutating func sleepInBetween() {
        hear("r-1", at: 90)
        #expect(said(.presence(.fallingAsleep(Self.look(100, input: 98))))[.thisMac]?.heard == CatalogClient.Heard(now: "r-1", input: "r-1"))
        // By a clock that stood still, half a second after the Mac woke.
        hear("r-2", at: 100.5)
        #expect(looked(Self.look(101, input: nil)).isEmpty)
        #expect(looked(Self.look(105, input: 104, isForAll: true))[.thisMac]?.heard == CatalogClient.Heard(now: "r-2", input: "r-2"))
    }

    /// A tab finishes, and the person who sees it quits by a key a moment later, or had begun to.
    @Test(arguments: [(101.0, "r-2"), (99.9, "r-1")])
    mutating func quittingRightAfterItFinished(key: Double, mark: String) throws {
        hear("r-1", at: 90)
        _ = looked(Self.look(98, input: 97, isForAll: true))
        hear("r-2", at: 100)

        let effects = workspacesReduce(state: &state, action: .closing(.quitRequested(isSystemShutdown: true)))

        #expect(effects.contains(.presence(.leave)))
        #expect(!effects.contains(.closing(.answerQuit(true))))

        let word = try #require(said(.presence(.leaving(Self.look(101.2, input: key))))[.thisMac])

        #expect(word.away == "quit")
        #expect(word.heard == CatalogClient.Heard(now: "r-2", input: mark))
    }
}
