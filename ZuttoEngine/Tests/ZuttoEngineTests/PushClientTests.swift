//
//  PushClientTests.swift
//  ZuttoEngineTests
//

import Foundation
import Testing
@testable import ZuttoClient
@testable import ZuttoEngine
@testable import ZuttoProtocol

/// What the app says of itself to the machines' agents, and when: facts, by which they decide
/// whether this phone or another one is told.
struct PushClientTests {
    private static let home = MachineRecord.sample(1, name: "Home", host: "192.168.1.20")
    private static let studio = MachineRecord.sample(2, name: "Studio", host: "192.168.1.30")
    private static let away = MachineRecord.sample(3, name: "Away", host: "home.example")

    private static let session = "00000000-0000-4000-8000-0000000000A1"
    private static let other = "00000000-0000-4000-8000-0000000000A2"

    /// Two machines, both connected, with notifications as they are at first: off.
    private static func connected() -> PlayedPush {
        var play = PlayedPush.started(machines: [home, studio])

        play.connect(home.id, sessions: [session, other])
        play.connect(studio.id, sessions: [session])

        return play
    }

    /// The same, with a tab of the first on the screen.
    private static func watching() -> PlayedPush {
        var play = connected()

        open(session, on: home, in: &play)
        play.clients = []

        return play
    }

    private static func open(_ session: String, on machine: MachineRecord, in play: inout PlayedPush) {
        play.open(WorkspaceTab.ID(machine: machine.id, session: session))
    }

    private static func say(_ state: String, began: Int? = 1, of session: String = session, in play: inout PlayedPush) {
        play.change {
            $0.catalog?.machines[home.id.catalog]?.statuses[session] = [
                CatalogProgramStatus(id: "", state: state, entered: began.map { [state: $0] }),
            ]
        }
    }

    private static func client(front: Bool = true, visible: [String] = [], heard: String? = nil) -> CatalogClient {
        CatalogClient(app: "this phone", kind: "iphone", facts: ["front": .flag(front)], visible: visible, heard: CatalogClient.Heard(now: heard))
    }

    /// The machine's agent tells that a session's program says this, with this mark.
    private static func tell(_ state: String, began: Int, of session: String = session, mark: String?, in play: inout PlayedPush) {
        var event = CatalogEvent.status([session: [CatalogProgramStatus(id: "", state: state, entered: [state: began])]])

        event.mark = mark
        play.send(.catalog(.told(home.id.catalog, event)))
    }

    /// What was said since the last look, by the machine's name.
    private static func heard(_ play: inout PlayedPush) -> [String: [CatalogClient]] {
        defer {
            play.clients = []
        }

        return Dictionary(grouping: play.clients) { $0.machine == studio.id ? "Studio" : $0.machine == home.id ? "Home" : "Away" }
            .mapValues { $0.map(\.client) }
    }

    // MARK: When it is said

    /// Also while this phone wants no notifications.
    @Test func aMachineHearsItAsItIsConnected() {
        var play = Self.connected()

        #expect(Self.heard(&play) == ["Home": [Self.client()], "Studio": [Self.client()]])

        play.send(.networkChanged(at: play.moment))
        #expect(Self.heard(&play).isEmpty)

        play.disconnect(Self.home.id)
        #expect(Self.heard(&play).isEmpty)
        play.connect(Self.home.id)
        #expect(Self.heard(&play) == ["Home": [Self.client()]])
    }

    /// Control Centre, a call, the app switcher, the lock: at once, and once.
    @Test func leavingIsSaidAtOnceAndOnce() {
        var play = Self.watching()

        play.send(.resignedActive)
        #expect(Self.heard(&play) == ["Home": [Self.client(front: false)], "Studio": [Self.client(front: false)]])

        play.leave()
        #expect(play.clients.isEmpty)
    }

    /// Back from Control Centre nothing was let go of, and the tab is still on the screen.
    @Test func backInFrontTheTabIsOnTheScreenAgain() {
        var play = Self.watching()

        play.send(.resignedActive)
        play.clients = []
        play.comeBack()
        #expect(Self.heard(&play) == ["Home": [Self.client(), Self.client(visible: [Self.session])], "Studio": [Self.client()]])
    }

    /// The system did not say that the app stops being active.
    @Test func aBackgroundWithoutAFirstSignIsSaidToo() {
        var play = Self.watching()

        play.leave()
        #expect(Self.heard(&play) == ["Home": [Self.client(front: false)], "Studio": [Self.client(front: false)]])
    }

    @Test func itIsSaidAgainWhileTheAppIsInFront() {
        var play = Self.watching()

        play.endClientWait()
        #expect(Self.heard(&play) == ["Home": [Self.client(visible: [Self.session])], "Studio": [Self.client()]])
        play.endClientWait()
        #expect(Self.heard(&play).count == 2)

        // Nobody is told that nothing changed while the app is not in front.
        play.send(.resignedActive)
        play.clients = []
        play.endClientWait()
        #expect(play.clients.isEmpty)
    }

    /// A wait from the time in front before does not begin a second row of them.
    @Test func anEarlierWaitMeansNothing() throws {
        var play = Self.connected()
        let earlier = try #require(play.clientWait)

        play.send(.resignedActive)
        play.comeBack()
        play.clients = []
        play.send(.speak(earlier))
        #expect(play.clients.isEmpty)
        #expect(play.clientWait == earlier + 1)
    }

    /// An agent from before does not know the word. The next connection may be another agent's.
    @Test func anAgentThatDoesNotKnowItHearsItOnceOnAConnection() {
        var play = Self.connected()
        var reply = CatalogReply.push(id: CatalogOwnID.client, CatalogPushReport(), revision: 1)

        reply.push = nil
        reply.status = 64
        play.clients = []
        play.send(.catalog(.replied(Self.home.id.catalog, reply)))
        play.endClientWait()
        play.send(.resignedActive)
        #expect(Self.heard(&play).keys.sorted() == ["Studio"])

        play.disconnect(Self.home.id)
        play.connect(Self.home.id)
        #expect(Self.heard(&play) == ["Home": [Self.client(front: false)]])
    }

    /// 65 and 76 say nothing about the word itself.
    @Test(arguments: [Int32(0), 65, 76])
    func anyOtherAnswerChangesNothing(status: Int32) {
        var play = Self.connected()
        var reply = CatalogReply.push(id: CatalogOwnID.client, CatalogPushReport(), revision: 1)
        let before = play.state

        reply.push = nil
        reply.status = status
        play.send(.catalog(.replied(Self.home.id.catalog, reply)))
        #expect(play.state == before)
    }

    // MARK: What is on the screen

    @Test func anOpenTabIsSaidToItsMachineAlone() {
        var play = Self.connected()

        play.clients = []
        Self.open(Self.session, on: Self.home, in: &play)
        #expect(Self.heard(&play) == ["Home": [Self.client(visible: [Self.session])]])

        // The first is gone at once, and the other looked at a second later.
        Self.open(Self.other, on: Self.home, in: &play)
        #expect(Self.heard(&play) == ["Home": [Self.client(), Self.client(visible: [Self.other])]])

        play.change { $0.tab.open = nil; $0.tab.surfaces = [] }
        #expect(Self.heard(&play) == ["Home": [Self.client()]])
    }

    /// Not attached, or under a sheet, nobody sees it.
    @Test func onlyWhatThePersonCanSeeIsOnTheScreen() {
        var play = Self.connected()

        play.clients = []
        play.change { $0.tab.open = OpenTab(WorkspaceTab.ID(machine: Self.home.id, session: Self.session)) }
        #expect(play.clients.isEmpty)

        Self.open(Self.session, on: Self.home, in: &play)
        play.clients = []
        play.send(.covered(true))
        #expect(Self.heard(&play) == ["Home": [Self.client()]])
        play.send(.covered(false))
        #expect(Self.heard(&play) == ["Home": [Self.client(visible: [Self.session])]])
    }

    /// Behind the cards of the tabs the terminal is in its place and attached. What finishes
    /// there was not seen, neither for the agent nor for the tab's dot.
    @Test func behindTheCardsNobodyLooks() {
        var play = Self.connected()
        let tab = WorkspaceTab.ID(machine: Self.home.id, session: Self.session)

        play.send(.tab(.surfaceAppeared(1, tab)))
        play.change { $0.tab.open?.attachment = SessionAttachment(phase: .attached) }
        play.clients = []

        play.send(.tab(.surfaceHid(1, true)))
        #expect(Self.heard(&play) == ["Home": [Self.client()]])
        Self.say("done", in: &play)
        #expect(play.clients.isEmpty)
        #expect(play.state.seen.isEmpty)

        play.send(.tab(.surfaceHid(1, false)))
        #expect(Self.heard(&play) == ["Home": [Self.client(visible: [Self.session])]])
        #expect(play.state.seen.count == 1)

        // Another surface has it in sight.
        play.send(.tab(.surfaceHid(1, true)))
        play.clients = []
        play.send(.tab(.surfaceAppeared(2, tab)))
        #expect(Self.heard(&play) == ["Home": [Self.client(visible: [Self.session])]])

        // One that is hidden as it comes.
        play.send(.tab(.surfaceDisappeared(2)))
        play.clients = []
        play.send(.tab(.surfaceDisappeared(1)))
        play.send(.tab(.surfaceAppeared(3, tab, isHidden: true)))
        #expect(play.clients.isEmpty)
    }

    /// What finished is news for as long as the person cannot see it, and none once they do.
    @Test(arguments: [MobileAction.push(.covered(true)), .resignedActive])
    func whatFinishesOutOfSightStaysNews(_ hides: MobileAction) {
        var play = Self.watching()

        play.send(hides)
        Self.say("done", in: &play)
        #expect(play.state.seen.isEmpty)

        play.send(.push(.covered(false)))
        play.comeBack()
        #expect(play.state.seen.count == 1)
    }

    /// An ended tab has a notice over it, though it is still attached.
    @Test func underANoticeNobodyLooksAtTheTerminal() {
        var play = Self.watching()

        play.change { $0.catalog?.machines[Self.home.id.catalog]?.mirror = Catalog(id: "C", revision: 2) }
        #expect(Self.heard(&play) == ["Home": [Self.client()]])
    }

    /// The agent takes something for seen only when the app spoke after it began: so the app
    /// does at once, and not when it is left.
    @Test(arguments: ["blocked", "error", "done"])
    func whatHappensOnTheScreenIsAnsweredAtOnce(state: String) {
        var play = Self.watching()

        Self.say(state, in: &play)
        #expect(Self.heard(&play) == ["Home": [Self.client(visible: [Self.session])]])

        // It goes on standing, which is no news; the program works on, which is none either.
        play.send(.networkChanged(at: play.moment))
        Self.say("working", began: 2, in: &play)
        #expect(play.clients.isEmpty)

        // And it is so again.
        Self.say(state, began: 3, in: &play)
        #expect(Self.heard(&play) == ["Home": [Self.client(visible: [Self.session])]])
    }

    // MARK: A glance

    /// A tab that is on the screen for less than a second was not looked at: a question in it would
    /// be told to nobody any more. The word that it was is due though nothing else happens.
    @Test func aTabIsLookedAtAfterASecond() {
        var play = Self.connected()

        play.looksAtOnce = false
        play.clients = []
        Self.open(Self.session, on: Self.home, in: &play)
        Self.tell("blocked", began: 1, mark: "a-2", in: &play)
        #expect(play.clients.isEmpty)

        play.endGlance()
        #expect(Self.heard(&play) == ["Home": [Self.client(visible: [Self.session], heard: "a-2")]])

        // From then on what happens there is said as it happens.
        Self.tell("done", began: 3, mark: "a-3", in: &play)
        #expect(Self.heard(&play) == ["Home": [Self.client(visible: [Self.session], heard: "a-3")]])
        play.endGlance()
        #expect(play.clients.isEmpty)
    }

    /// Swiped through, on to the third: the glance at the one in between ends nothing.
    @Test func aTabThatIsSwipedThroughIsNotLookedAt() throws {
        var play = Self.watching()

        play.looksAtOnce = false
        Self.open(Self.other, on: Self.home, in: &play)
        #expect(Self.heard(&play) == ["Home": [Self.client()]])

        let earlier = try #require(play.glance)

        Self.open(Self.session, on: Self.home, in: &play)
        play.send(.looked(earlier))
        #expect(play.clients.isEmpty)
        play.endGlance()
        #expect(Self.heard(&play) == ["Home": [Self.client(visible: [Self.session])]])
    }

    @Test func whoLeavesWithinTheSecondDidNotLook() {
        var play = Self.connected()

        play.looksAtOnce = false
        Self.open(Self.session, on: Self.home, in: &play)
        play.clients = []
        play.send(.resignedActive)
        #expect(Self.heard(&play)["Home"] == [Self.client(front: false)])
        play.endGlance()
        #expect(play.clients.isEmpty)
    }

    /// Each name hears of the look, and none of the glance.
    @Test func aGlanceIsOneUnderEveryName() {
        var play = PlayedPush.started(machines: [Self.home, Self.away])

        play.connect(Self.home.id, catalog: "C", sessions: [Self.session])
        play.connect(Self.away.id, catalog: "C", sessions: [Self.session])
        play.looksAtOnce = false
        play.clients = []
        Self.open(Self.session, on: Self.home, in: &play)
        #expect(play.clients.isEmpty)
        play.endGlance()

        let seen = [Self.client(visible: [Self.session])]

        #expect(Self.heard(&play) == ["Home": seen, "Away": seen])
    }

    /// What the person saw is what the app had heard as it spoke: the word that is said for an
    /// event has the mark of that very event, and what comes later in any tab is no reason to
    /// speak.
    @Test func aWordSaysWhatTheAppHadHeard() {
        var play = Self.watching()

        Self.tell("working", began: 1, mark: "a-1", in: &play)
        #expect(play.clients.isEmpty)
        Self.tell("done", began: 2, mark: "a-2", in: &play)
        #expect(Self.heard(&play) == ["Home": [Self.client(visible: [Self.session], heard: "a-2")]])

        Self.tell("blocked", began: 3, of: Self.other, mark: "a-3", in: &play)
        Self.tell("working", began: 4, mark: "a-4", in: &play)
        #expect(play.clients.isEmpty)
        play.endClientWait()
        #expect(Self.heard(&play) == ["Home": [Self.client(visible: [Self.session], heard: "a-4")], "Studio": [Self.client()]])

        // Opened after it finished: the mark is the last there is.
        Self.open(Self.other, on: Self.home, in: &play)
        #expect(Self.heard(&play) == ["Home": [Self.client(heard: "a-4"), Self.client(visible: [Self.other], heard: "a-4")]])

        // With no tab on the screen too, by which an agent drops what the rules drop.
        play.send(.resignedActive)
        #expect(Self.heard(&play)["Home"] == [Self.client(front: false, heard: "a-4")])
    }

    /// An agent from before gives no marks.
    @Test func withoutAMarkNothingIsSaidOfIt() {
        var play = Self.watching()

        Self.tell("done", began: 2, mark: nil, in: &play)
        #expect(Self.heard(&play) == ["Home": [Self.client(visible: [Self.session])]])
    }

    /// The program says no times.
    @Test func withoutATimeEachBeginningCounts() {
        var play = Self.watching()

        Self.say("done", began: nil, in: &play)
        Self.say("working", began: nil, in: &play)
        Self.say("done", began: nil, in: &play)
        #expect(Self.heard(&play)["Home"]?.count == 2)
    }

    @Test(arguments: ["working", "idle", "something new"])
    func nothingIsSaidOfOtherStates(state: String) {
        var play = Self.watching()

        Self.say(state, in: &play)
        #expect(play.clients.isEmpty)
    }

    @Test func whatHappensInAnotherTabIsNoReasonToSpeak() {
        var play = Self.watching()

        Self.say("done", of: Self.other, in: &play)
        #expect(play.clients.isEmpty)
    }

    private static func dropping(_ states: String...) -> CatalogPushRules {
        var rules = CatalogPushRules.usual

        for state in states {
            rules.states?[state]?.whileActive?["iphone"] = "drop"
        }

        return rules
    }

    /// The agent drops only what the app had heard of: else the person who leaves within the 20
    /// seconds is told of it.
    @Test func whatTheRulesDropInAnyTabIsAReasonToSpeak() {
        var play = Self.watching()

        play.change { $0.push.rules = Self.dropping("done") }
        #expect(Self.heard(&play).isEmpty)

        Self.tell("done", began: 1, of: Self.other, mark: "a-2", in: &play)
        #expect(Self.heard(&play) == ["Home": [Self.client(visible: [Self.session], heard: "a-2")]])

        // Once for each beginning, and not for what is held as ever.
        Self.tell("done", began: 1, of: Self.other, mark: "a-3", in: &play)
        Self.tell("blocked", began: 2, of: Self.other, mark: "a-4", in: &play)
        #expect(Self.heard(&play).isEmpty)
        Self.tell("done", began: 3, of: Self.other, mark: "a-5", in: &play)
        #expect(Self.heard(&play) == ["Home": [Self.client(visible: [Self.session], heard: "a-5")]])

        // Away from the app nothing is dropped, and nothing said.
        play.send(.resignedActive)
        #expect(Self.heard(&play)["Home"] == [Self.client(front: false, heard: "a-5")])
        Self.tell("done", began: 4, of: Self.other, mark: "a-6", in: &play)
        #expect(Self.heard(&play).isEmpty)
    }

    /// With no tab open, and for what was there before the rules.
    @Test func rulesThatDropWhatIsThereAreAReasonToSpeak() {
        var play = Self.connected()

        Self.tell("done", began: 1, mark: "a-2", in: &play)
        play.clients = []
        play.change { $0.push.rules = Self.dropping("done", "error") }
        #expect(Self.heard(&play) == ["Home": [Self.client(heard: "a-2")]])
    }

    /// It finished before the person opened it: they see it now.
    @Test func openingATabThatFinishedSaysSo() {
        var play = Self.connected()

        Self.say("done", in: &play)
        play.clients = []
        Self.open(Self.session, on: Self.home, in: &play)
        #expect(Self.heard(&play) == ["Home": [Self.client(visible: [Self.session])]])
    }

    /// Finished on the screen, left, and Control Centre while a question is open: the row of
    /// words an agent gets, in this order.
    @Test func finishedOnTheScreenAndLeft() {
        var play = Self.watching()

        Self.say("done", in: &play)
        play.send(.resignedActive)
        play.leave()
        #expect(Self.heard(&play)["Home"] == [Self.client(visible: [Self.session]), Self.client(front: false)])
    }

    // MARK: One computer under two names

    /// The agent listens to the newest connection, whichever name that has.
    @Test func bothNamesSayTheSameOfTheScreen() {
        var play = PlayedPush.started(machines: [Self.home, Self.studio, Self.away])

        play.connect(Self.home.id, catalog: "C", sessions: [Self.session])
        play.connect(Self.studio.id, sessions: [Self.session])
        play.connect(Self.away.id, catalog: "C", sessions: [Self.session])
        play.clients = []
        Self.open(Self.session, on: Self.home, in: &play)

        let seen = [Self.client(visible: [Self.session])]

        #expect(Self.heard(&play) == ["Home": seen, "Away": seen])

        Self.say("done", in: &play)
        #expect(Self.heard(&play)["Home"] == seen)

        // Each name has a connection of its own, and hears what is told at another moment.
        play.change {
            $0.catalog?.machines[Self.home.id.catalog]?.mark = "a-5"
            $0.catalog?.machines[Self.away.id.catalog]?.mark = "a-4"
        }
        play.endClientWait()
        #expect(Self.heard(&play) == [
            "Home": [Self.client(visible: [Self.session], heard: "a-5")],
            "Away": [Self.client(visible: [Self.session], heard: "a-4")],
            "Studio": [Self.client()],
        ])
    }

    /// The tab is open under one name whose connection stands still unnoticed, and the other name
    /// brings that it finished: the person has the old picture before them, so nothing is seen.
    @Test func anotherNameSaysNothingOfWhatTheTabDoesNotShowYet() throws {
        var play = PlayedPush.started(machines: [Self.home, Self.away])
        let done = [CatalogProgramStatus(id: "", state: "done", entered: ["done": 7])]

        play.connect(Self.home.id, catalog: "C", sessions: [Self.session, Self.other])
        play.connect(Self.away.id, catalog: "C", sessions: [Self.session, Self.other])
        Self.open(Self.session, on: Self.home, in: &play)
        play.clients = []

        play.change {
            $0.catalog?.machines[Self.away.id.catalog]?.statuses[Self.session] = done
            $0.catalog?.machines[Self.away.id.catalog]?.mark = "a-5"
        }
        #expect(Self.heard(&play).isEmpty)

        // Nor with what is said anyway.
        play.endClientWait()
        #expect(Self.heard(&play)["Away"] == [Self.client(visible: [Self.session])])

        // Its own connection brings it, and both say so at once.
        play.change {
            $0.catalog?.machines[Self.home.id.catalog]?.statuses[Self.session] = done
            $0.catalog?.machines[Self.home.id.catalog]?.mark = "a-5"
        }

        let seen = [Self.client(visible: [Self.session], heard: "a-5")]

        #expect(Self.heard(&play) == ["Home": seen, "Away": seen])

        // The other way round the later one is the one that has seen less, which its mark says.
        play.change {
            $0.catalog?.machines[Self.home.id.catalog]?.statuses[Self.session] = [CatalogProgramStatus(id: "", state: "blocked", entered: ["blocked": 9])]
            $0.catalog?.machines[Self.home.id.catalog]?.mark = "a-6"
        }
        #expect(Self.heard(&play) == ["Home": [Self.client(visible: [Self.session], heard: "a-6")]])
    }

    /// An agent takes a connection that says nothing for a minute for one that hangs, whatever
    /// another connection of this app says: each has to hear everything, also when nothing
    /// changed, and with a word or two that got lost on the way.
    @Test func eachNameHearsEverythingInTimeThoughNothingChanges() {
        #expect(PushClient.step * 3 <= .seconds(60))

        var play = PlayedPush.started(machines: [Self.home, Self.studio, Self.away])

        play.connect(Self.home.id, catalog: "C", sessions: [Self.session])
        play.connect(Self.studio.id, sessions: [Self.session])
        play.connect(Self.away.id, catalog: "C", sessions: [Self.session])
        Self.open(Self.session, on: Self.away, in: &play)

        for _ in 0 ..< 5 {
            play.clients = []
            play.endClientWait()
            #expect(Self.heard(&play) == [
                "Home": [Self.client(visible: [Self.session])],
                "Away": [Self.client(visible: [Self.session])],
                "Studio": [Self.client()],
            ])
        }
    }

    // MARK: Nobody

    @Test func aMadeUpStoreSaysNothing() {
        var play = PlayedPush(machines: [Self.home])

        play.change { $0.push.client.isSilent = true }
        play.start()
        play.connect(Self.home.id, sessions: [Self.session])
        Self.open(Self.session, on: Self.home, in: &play)
        play.send(.resignedActive)
        #expect(play.clients.isEmpty)
        #expect(play.clientWait == nil)
    }
}
