//
//  PushTapTests.swift
//  ZuttoEngineTests
//

import Foundation
import Testing
@testable import ZuttoClient
@testable import ZuttoEngine
@testable import ZuttoProtocol
@testable import ZuttoPush

/// What a notification leads to that the person taps, what is shown of one that arrives while
/// the app is in front, and which goes as the person looks at its tab.
struct PushTapTests {
    private static let one = MachineRecord.sample(1)
    private static let two = MachineRecord.sample(2, name: "Attic", host: "attic.example")

    /// The sessions, whose ids are UUIDs as an agent has them.
    private static let session = "A0000000-0000-4000-8000-000000000001"
    private static let other = "A0000000-0000-4000-8000-000000000002"

    private static let tab = WorkspaceTab.ID(machine: one.id, session: session)

    private static func message(_ kind: PushKind = .blocked, session: String? = session, began: Int? = nil, for keys: PushKeys) throws -> PushEnvelope {
        let body = try PushContent(id: "x", at: 1, kind: kind, session: session, began: began.map { $0 + 1 }).sealed(for: keys.recipient)

        return try #require(PushEnvelope(["v": 1, "s": keys.phone.uuidString, "m": body.base64URL]))
    }

    private static func keys(_ play: PlayedPush, _ index: Int = 0) throws -> PushKeys {
        try #require(play.shared.machines[index].keys)
    }

    private static func tap(_ envelope: PushEnvelope?, at seconds: Double = 0) -> PushAction {
        .tapped(PushTap(envelope: envelope, arrived: Date(timeIntervalSince1970: seconds)))
    }

    // MARK: What a tap leads to

    @Test func aTapLeadsToItsTab() throws {
        var play = PlayedPush.on()

        play.connect(Self.one.id, sessions: [Self.session])
        try play.send(Self.tap(Self.message(for: Self.keys(play))))
        #expect(play.state.push.taps.target == .tab(Self.tab))

        play.send(.showedTarget)
        #expect(play.state.push.taps.target == nil)
        #expect(play.state.push.taps.tap == nil)
    }

    /// The system tells of the tap that starts the app twice. Another notification about the
    /// same tab is another tap.
    @Test func theSameTapCountsOnce() throws {
        var play = PlayedPush.on()
        let envelope = try Self.message(for: Self.keys(play))

        play.connect(Self.one.id, sessions: [Self.session])
        play.send(Self.tap(envelope))
        play.send(.showedTarget)
        play.send(Self.tap(envelope))
        #expect(play.state.push.taps.target == nil)

        play.send(Self.tap(envelope, at: 60))
        #expect(play.state.push.taps.target == .tab(Self.tab))
    }

    /// A machine that is not reached yet: the tab's own screen says so.
    @Test func aTabOfAMachineThatIsNotReachedIsShown() throws {
        var play = PlayedPush.on()

        try play.send(Self.tap(Self.message(for: Self.keys(play))))

        #expect(play.state.push.taps.target == .tab(Self.tab))
        #expect(TerminalShown(nil, play.state.facts(of: Self.tab)).cover != .gone)
    }

    @Test func aTabThatWasClosedIsSaidToBe() throws {
        var play = PlayedPush.on()

        play.connect(Self.one.id, sessions: [Self.other])
        try play.send(Self.tap(Self.message(for: Self.keys(play))))

        #expect(play.state.push.taps.target == .closedTab)
    }

    /// The tab was opened while the app was away: the list from before has none, and does not
    /// say that it is gone. The next one does.
    @Test(arguments: [true, false])
    func aListFromBeforeDoesNotSayThatATabIsGone(isThere: Bool) throws {
        var play = PlayedPush.on()

        play.connect(Self.one.id, catalog: "C", sessions: [Self.other])
        play.disconnect(Self.one.id)
        try play.send(Self.tap(Self.message(for: Self.keys(play))))

        #expect(play.state.push.taps.target == .tab(Self.tab))
        #expect(TerminalShown(nil, play.state.facts(of: Self.tab)).cover != .gone)

        play.connect(Self.one.id, catalog: "C", sessions: isThere ? [Self.other, Self.session] : [Self.other])
        #expect((TerminalShown(nil, play.state.facts(of: Self.tab)).cover == .gone) == !isThere)
        #expect(play.state.push.taps.expected == nil)
    }

    @Test func whatIsNoMessageAboutATabLeadsToTheList() throws {
        var play = PlayedPush.on(machines: [Self.one, Self.two])
        let removed = try Self.message(for: Self.keys(play, 1))

        play.send(.machines(.remove(Self.two.id)))

        for (number, envelope) in try [nil, removed, Self.message(for: PushKeys()), Self.message(session: nil, for: Self.keys(play))].enumerated() {
            play.send(Self.tap(envelope, at: Double(number)))
            #expect(play.state.push.taps.target == .list)
            play.send(.showedTarget)
        }
    }

    @Test func theTestLeadsToItsScreen() throws {
        var play = PlayedPush.on()

        try play.send(Self.tap(Self.message(.test, session: nil, for: Self.keys(play))))
        #expect(play.state.push.taps.target == .notifications)
    }

    /// The app starts for the tap: what it leads to is known with the keys, and until then
    /// nothing else is to be shown for it.
    @Test func aTapWaitsForTheKeys() throws {
        var play = PlayedPush.on()
        let envelope = try Self.message(for: Self.keys(play))

        play.holding = [.keys]
        play.restart()
        play.send(Self.tap(envelope))
        #expect(play.state.push.taps.target == .awaited)

        // Nobody shows it yet, and it is not lost.
        play.send(.showedTarget)
        #expect(play.state.push.taps.target == .awaited)

        play.release(.keys)
        #expect(play.state.push.taps.target == .tab(Self.tab))
    }

    /// It asks nothing of a machine: whoever passes messages on could write what is around one.
    @Test func aTapSendsNothing() throws {
        var play = PlayedPush.on()

        play.connect(Self.one.id, sessions: [Self.session])
        play.reply(Self.one.id)

        let told = play.told.count

        _ = play.look()
        try play.send(Self.tap(Self.message(for: Self.keys(play))))
        #expect(play.told.count == told)
        #expect(play.look().isEmpty)
    }

    // MARK: In front

    /// A phone whose person looks at a tab.
    private static func watching(_ id: Machine.ID, session: String = session, machines: [MachineRecord] = [one]) -> PlayedPush {
        var play = PlayedPush.on(machines: machines)

        play.connect(id, catalog: "C", sessions: [session])
        _ = play.look()
        play.open(WorkspaceTab.ID(machine: id, session: session))

        return play
    }

    @Test func aMessageAboutTheTabOnScreenShowsNothing() throws {
        let play = Self.watching(Self.one.id)
        let keys = try Self.keys(play)

        #expect(try play.state.showing(of: Self.message(for: keys)) == .nothing)
        #expect(try play.state.showing(of: Self.message(session: Self.other, for: keys)) == .banner)
        #expect(try play.state.showing(of: Self.message(.test, session: nil, for: keys)) == .bannerWithSound)
        #expect(play.state.showing(of: nil) == .banner)
    }

    /// The agent sends it by the rules though the tab is on the screen, and counts it as told.
    @Test func whatTheRulesTellAnywayIsShown() throws {
        var play = Self.watching(Self.one.id)
        let keys = try Self.keys(play)
        var rules = NotificationRules.usual

        rules.finished.onPhone = .tells
        play.send(.rules(rules.shared))
        #expect(try play.state.showing(of: Self.message(.done, for: keys)) == .banner)
        #expect(try play.state.showing(of: Self.message(.blocked, for: keys)) == .nothing)
        #expect(try play.state.showing(of: Self.message(.error, for: keys)) == .nothing)

        // Held for five minutes at most, and that is over.
        rules = .usual
        rules.needsYou.longest = 300
        play.send(.rules(rules.shared))
        #expect(try play.state.showing(of: Self.message(.blocked, began: -299_999, for: keys)) == .nothing)
        #expect(try play.state.showing(of: Self.message(.blocked, began: -300_000, for: keys)) == .banner)
        #expect(try play.state.showing(of: Self.message(.done, began: -300_000, for: keys)) == .nothing)
    }

    /// In the first second nobody looked yet, and the agent counts it as told: it is shown, and
    /// goes once the person did look.
    @Test func whatComesWithinAGlanceIsShown() throws {
        var play = PlayedPush.on(machines: [Self.one])

        play.connect(Self.one.id, catalog: "C", sessions: [Self.session])
        play.looksAtOnce = false
        play.open(WorkspaceTab.ID(machine: Self.one.id, session: Self.session))
        _ = play.look()

        let keys = try Self.keys(play)
        let away = PushEffect.takeNoticeAway(keys.noticeID(session: Self.session))

        #expect(try play.state.showing(of: Self.message(.blocked, for: keys)) == .banner)
        play.endGlance()
        #expect(play.look() == [away])
        #expect(try play.state.showing(of: Self.message(.blocked, for: keys)) == .nothing)
    }

    // MARK: Taking away

    @Test func theNotificationGoesAsThePersonLooksAtTheTab() throws {
        var play = Self.watching(Self.one.id)
        let away = try PushEffect.takeNoticeAway(Self.keys(play).noticeID(session: Self.session))

        #expect(play.look() == [away])

        play.send(.networkChanged(at: play.moment))
        #expect(play.look().isEmpty)

        // One that came while the app was away goes as it is back with the tab.
        play.leave()
        #expect(!play.look().contains(away))
        play.comeBack()
        play.change { $0.tab.open?.attachment = SessionAttachment(phase: .attached) }
        #expect(play.look().filter { $0 == away }.count == 1)
    }

    /// Under Control Centre nobody looks at the tab: its agent was told so, and what it sends once
    /// it waited for them is shown. It goes as they are back.
    @Test func whileTheAppIsNotActiveAMessageAboutTheTabIsShown() throws {
        var play = Self.watching(Self.one.id)
        let keys = try Self.keys(play)
        let away = PushEffect.takeNoticeAway(keys.noticeID(session: Self.session))

        #expect(try play.state.showing(of: Self.message(for: keys)) == .nothing)

        _ = play.look()
        play.send(.resignedActive)
        #expect(play.clients.last?.client.visible == [])
        play.endClientWait()
        #expect(try play.state.showing(of: Self.message(for: keys)) == .banner)
        #expect(play.look().isEmpty)

        play.comeBack()
        #expect(play.look().filter { $0 == away }.count == 1)
        #expect(try play.state.showing(of: Self.message(for: keys)) == .nothing)
        #expect(play.clients.last?.client.visible == [Self.session])
    }

    /// Under a sheet nobody looks at the tab: its message is shown, and stays until the sheet
    /// is gone.
    @Test func underASheetTheTabIsNotLookedAt() throws {
        var play = Self.watching(Self.one.id)
        let keys = try Self.keys(play)
        let away = PushEffect.takeNoticeAway(keys.noticeID(session: Self.session))

        _ = play.look()
        play.send(.covered(true))
        #expect(try play.state.showing(of: Self.message(for: keys)) == .banner)
        #expect(play.look().isEmpty)

        play.send(.covered(false))
        #expect(play.look() == [away])
        #expect(try play.state.showing(of: Self.message(for: keys)) == .nothing)
    }

    /// The messages of a computer under two names are sealed for the first one.
    @Test func aTabUnderAnotherNameIsTheSameTab() throws {
        var play = PlayedPush.on(machines: [Self.one, Self.two])

        play.connect(Self.one.id, catalog: "C", sessions: [Self.session])
        play.connect(Self.two.id, catalog: "C", sessions: [Self.session])
        _ = play.look()
        play.open(WorkspaceTab.ID(machine: Self.two.id, session: Self.session))

        // Its agent may have told this phone under either.
        let both = try [Self.keys(play), Self.keys(play, 1)]

        #expect(play.look() == both.map { .takeNoticeAway($0.noticeID(session: Self.session)) })

        for keys in both {
            #expect(try play.state.showing(of: Self.message(for: keys)) == .nothing)
        }
    }

    // MARK: Two names

    private static func names() -> PlayedPush {
        var play = PlayedPush.on(machines: [one, two])
        let list = SavedList(catalog: Catalog(id: "C", revision: 1))

        play.send(.savedListsRead([one.id: list, two.id: list]))

        return play
    }

    private static func tab(_ machine: MachineRecord) -> WorkspaceTab.ID {
        WorkspaceTab.ID(machine: machine.id, session: session)
    }

    @Test func aTapLeadsToTheNameThatIsConnected() throws {
        var play = Self.names()

        play.connect(Self.two.id, catalog: "C", sessions: [Self.session])
        try play.send(Self.tap(Self.message(for: Self.keys(play))))
        #expect(play.state.push.taps.target == .tab(Self.tab(Self.two)))

        // Its own name counts first.
        play.send(.showedTarget)
        play.connect(Self.one.id, catalog: "C", sessions: [Self.session])
        try play.send(Self.tap(Self.message(for: Self.keys(play)), at: 1))
        #expect(play.state.push.taps.target == .tab(Self.tab(Self.one)))
    }

    @Test func aTabThatIsClosedUnderTheConnectedNameIsClosed() throws {
        var play = Self.names()

        play.connect(Self.two.id, catalog: "C", sessions: [Self.other])
        try play.send(Self.tap(Self.message(for: Self.keys(play))))
        #expect(play.state.push.taps.target == .closedTab)
    }

    /// The app starts for the tap, and nothing is connected yet.
    @Test func theOtherNameThatIsConnectedAMomentLaterTakesTheTab() throws {
        var play = Self.names()

        try play.send(Self.tap(Self.message(for: Self.keys(play))))
        #expect(play.state.push.taps.target == .tab(Self.tab(Self.one)))
        play.send(.showedTarget)
        play.change { $0.tab.open = OpenTab(Self.tab(Self.one)) }

        play.connect(Self.two.id, catalog: "C", sessions: [Self.session])
        #expect(play.state.push.taps.target == .tab(Self.tab(Self.two)))
        #expect(play.state.push.taps.waiting == nil)
    }

    /// The person went elsewhere meanwhile, or the machine is reached under its own name.
    @Test func aTabThatWasLeftIsNotOpenedAgain() throws {
        for isLeft in [true, false] {
            var play = Self.names()

            try play.send(Self.tap(Self.message(for: Self.keys(play))))
            play.send(.showedTarget)
            play.change { $0.tab.open = OpenTab(Self.tab(Self.one)) }

            if isLeft {
                play.change { $0.tab.open = nil }
            } else {
                play.connect(Self.one.id, catalog: "C", sessions: [Self.session])
            }

            play.connect(Self.two.id, catalog: "C", sessions: [Self.session])
            #expect(play.state.push.taps.target == nil)
        }
    }
}
