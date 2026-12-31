//
//  PushDeskTests.swift
//  ZuttoAgentTests
//

import Foundation
import Synchronization
import Testing
@testable import ZuttoAgent
@testable import ZuttoAgentTestSupport
@testable import ZuttoPush
@testable import ZuttoRelay
@testable import ZuttoRelayTestSupport

/// The desk between the keeper and the push server, with a clock the test sets and a server
/// it plays: what a phone asks, what is kept, and which answer counts for what.
@Suite(.serialized)
@MainActor
struct PushDeskTests {
    private static let session = "5E55-1"
    private static let start = 1_798_570_000_000

    private let folder: TemporaryFolder
    private let clock = FakeWallClock(start)
    private let bench = PushPhoneBench()
    private let held = HeldPushSending()
    private let desk: PushDesk

    init() throws {
        folder = try TemporaryFolder()
        desk = Self.desk(in: folder, clock: clock)
        desk.sending = held
        // Nobody is at the Mac, also not for the first half a minute.
        desk.endQuietStart()
    }

    private static func desk(in folder: TemporaryFolder, clock: FakeWallClock) -> PushDesk {
        let desk = PushDesk(file: CatalogFile(place: CatalogPlace(folder: folder.url.path)), sessions: [session], clock: Self.moments(of: clock), log: .none)

        desk.subject = { id in
            PushSubject(catalog: "C", session: CatalogSession(id: id, socket: "/t/s", workspace: nil, name: "build"), workspace: nil, title: nil, app: "claude")
        }

        return desk
    }

    /// Both clocks go as the test sets the one.
    private static func moments(of clock: FakeWallClock) -> @Sendable () -> PushMoment? {
        { clock.read().map { PushMoment(wall: $0, steady: $0) } }
    }

    private var path: String {
        folder.url.path + "/push.json"
    }

    private var file: String? {
        FileManager.default.contents(atPath: path).map { String(decoding: $0, as: UTF8.self) }
    }

    private func at(_ seconds: Int) -> Int {
        Self.start + seconds * 1_000
    }

    @discardableResult
    private func subscribe(_ push: CatalogPush? = nil, to other: PushDesk? = nil) -> CatalogReply {
        (other ?? desk).subscribe(.pushSubscribe(id: 1, push ?? bench.push()), revision: 5)
    }

    /// Has the session wait for the person since these seconds after the start, and now.
    private func block(_ seconds: Int, to other: PushDesk? = nil) {
        clock.set(at(seconds))
        (other ?? desk).take(.reported(session: Self.session, records: [CatalogProgramStatus(id: "", state: "blocked", app: "claude", entered: ["blocked": at(seconds)])]))
    }

    private func result() -> String? {
        subscribe().push?.last?.result
    }

    // MARK: What a phone asks

    @Test func phoneIsToldAndTheAnswerIsKept() async throws {
        #expect(subscribe().status == SessionExitStatus.done)
        #expect(subscribe().push == CatalogPushReport())
        block(5)
        await waitUntil { held.sent.count == 1 }

        let message = try #require(held.sent.first)
        let content = try bench.opened(message)

        #expect(message.address == bench.address)
        #expect(message.topic == bench.keys.secret.topic(session: Self.session))
        #expect(content.kind == .blocked)
        #expect(content.session == Self.session)
        #expect(content.tab == "build")
        #expect(content.app == "claude")
        #expect(content.began == at(5))
        #expect(content.waiting == 1)

        held.answer(0, .taken)
        await waitUntil { result() == "sent" }
        #expect(subscribe().push?.last == CatalogPushReport.Last(at: at(5), result: "sent"))
        #expect(file?.contains(#""told":{"5E55-1":{"":{"blocked":\#(at(5))}}}"#) == true)
    }

    @Test func wrongFieldIsRefusedAndNothingIsKept() {
        var push = bench.push()

        push.scheme = "another"

        #expect(subscribe(push).status == CatalogReply.notApplicableStatus)
        #expect(desk.decider.phones.isEmpty)
        #expect(file == nil)
    }

    @Test func seventeenthPhoneIsRefused() {
        for _ in 0..<PushPhone.most {
            #expect(subscribe(PushPhoneBench().push()).status == SessionExitStatus.done)
        }

        #expect(subscribe().status == CatalogReply.notApplicableStatus)
        #expect(desk.decider.phones.count == PushPhone.most)
    }

    @Test func phoneIsTakenOffAlsoWhenItIsNotKnown() {
        let request = CatalogRequest.pushUnsubscribe(id: 2, phone: bench.id.lowercased())

        #expect(desk.unsubscribe(request, revision: 5).status == SessionExitStatus.done)
        subscribe()
        #expect(desk.unsubscribe(request, revision: 5).status == SessionExitStatus.done)
        #expect(desk.decider.phones.isEmpty)
        #expect(file == #"{"format":1,"phones":[]}"# + "\n")
        #expect(desk.unsubscribe(.pushUnsubscribe(id: 3, phone: "none"), revision: 5).status == CatalogReply.notApplicableStatus)
    }

    // MARK: What is kept

    /// What the file does not take did not happen: the phone hears it and asks again.
    @Test func changeThatCannotBeWrittenIsNotMade() throws {
        // A folder where the new file would be written.
        try FileManager.default.createDirectory(atPath: path + ".new/x", withIntermediateDirectories: true)
        #expect(subscribe().status == CatalogReply.cannotWriteStatus)
        #expect(desk.decider.phones.isEmpty)

        try FileManager.default.removeItem(atPath: path + ".new")
        #expect(subscribe().status == SessionExitStatus.done)

        try FileManager.default.createDirectory(atPath: path + ".new/x", withIntermediateDirectories: true)
        #expect(desk.unsubscribe(.pushUnsubscribe(id: 2, phone: bench.id), revision: 5).status == CatalogReply.cannotWriteStatus)
        #expect(desk.decider.phones.map(\.phone) == [bench.id])
    }

    /// What was told is written with the next thing that happens, when it could not be at once.
    @Test func whatCouldNotBeWrittenIsWrittenLater() async throws {
        subscribe()
        try FileManager.default.createDirectory(atPath: path + ".new/x", withIntermediateDirectories: true)
        block(5)
        await waitUntil { held.sent.count == 1 }
        held.answer(0, .taken)
        await waitUntil { !desk.decider.phones[0].told.isEmpty }
        #expect(file?.contains("told") == false)

        try FileManager.default.removeItem(atPath: path + ".new")
        desk.take(.timePassed)
        #expect(file?.contains("told") == true)
    }

    /// A later agent's phones are not lost to an older one: it takes none, and writes nothing.
    @Test func laterFormatIsLeftAlone() throws {
        let later = #"{"format":2,"phones":"another way"}"#
        let folder = try TemporaryFolder()

        try Data(later.utf8).write(to: folder.url.appending(path: "push.json"))

        let desk = Self.desk(in: folder, clock: clock)

        #expect(subscribe(to: desk).status == CatalogReply.cannotWriteStatus)
        #expect(desk.unsubscribe(.pushUnsubscribe(id: 2, phone: bench.id), revision: 5).status == CatalogReply.cannotWriteStatus)
        #expect(try String(contentsOf: folder.url.appending(path: "push.json"), encoding: .utf8) == later)
    }

    /// The next agent knows the phone, what it was told and what is still to be told.
    @Test func nextAgentGoesOn() async throws {
        subscribe()
        block(5)
        await waitUntil { held.sent.count == 1 }
        desk.close()
        // It took the message just as it closed: nobody writes that any more.
        held.answer(0, .taken)

        let next = Self.desk(in: folder, clock: clock)
        let sending = FakePushSending(.taken)

        next.sending = sending
        next.take(.reported(session: Self.session, records: [CatalogProgramStatus(id: "", state: "blocked", app: "claude", entered: ["blocked": at(5)])]))
        #expect(sending.sent.isEmpty)
        clock.set(at(5 + PushDecider.quietAtStart / 1_000))
        next.take(.timePassed)
        await waitUntil { sending.sent.count == 1 }

        // The same message by its name, so that the phone shows it once.
        #expect(try bench.opened(sending.sent[0]).id == bench.opened(held.sent[0]).id)
        await waitUntil { !next.decider.phones[0].told.isEmpty }

        let third = Self.desk(in: folder, clock: clock)

        #expect(third.decider.phones == next.decider.phones)
    }

    @Test func closedDeskWritesNothing() async throws {
        subscribe()
        block(5)
        await waitUntil { held.sent.count == 1 }

        let before = file

        desk.close()
        held.answer(0, .taken)
        #expect(subscribe(PushPhoneBench().push()).status == CatalogReply.cannotWriteStatus)
        try await Task.sleep(for: .milliseconds(50))
        #expect(file == before)
        #expect(desk.decider.phones[0].told.isEmpty)
    }

    // MARK: Which answer counts

    /// The phone asked again with another address while a message went to the old one, which
    /// the server then calls removed.
    @Test func answerOfAnOldAddressDoesNotForgetThePhone() async throws {
        var again = bench

        again.address = Data(repeating: 9, count: 32).base64URL
        subscribe()
        block(5)
        await waitUntil { held.sent.count == 1 }
        #expect(subscribe(again.push()).status == SessionExitStatus.done)
        await waitUntil { held.sent.count == 2 }
        #expect(held.sent[1].address == again.address)

        held.answer(0, .removed)
        try await Task.sleep(for: .milliseconds(50))
        #expect(desk.decider.phones.map(\.phone) == [bench.id])

        held.answer(1, .taken)
        await waitUntil { !desk.decider.phones[0].told.isEmpty }
        #expect(subscribe(again.push()).push?.last?.result == "sent")
    }

    @Test func removedPhoneIsForgotten() async {
        subscribe()
        block(5)
        await waitUntil { held.sent.count == 1 }
        held.answer(0, .removed)
        await waitUntil { desk.decider.phones.isEmpty }
        #expect(file == #"{"format":1,"phones":[]}"# + "\n")
    }

    /// Withdrawn as the person answered at the Mac, and there all the same.
    @Test func messageThatArrivedThoughItWasWithdrawnCounts() async {
        subscribe()
        block(5)
        await waitUntil { held.sent.count == 1 }
        clock.set(at(7))
        desk.take(PushDeciderBench.mac())
        held.answer(0, .taken)
        await waitUntil { !desk.decider.phones[0].told.isEmpty }
        #expect(subscribe().push?.last?.result == "sent")
    }

    /// It arrived though it was withdrawn, and another need is told by then: both count.
    @Test func lateArrivalCountsBesideAMessageAboutAnotherNeed() async throws {
        subscribe()
        block(5)
        await waitUntil { held.sent.count == 1 }
        block(40)
        await waitUntil { held.sent.count == 2 }
        held.answer(0, .taken)

        // It arrived, and the pause after it counts; what it was about is over.
        await waitUntil { desk.decider.sentAt.values.contains(at(40)) }
        #expect(desk.decider.sentAt.values.contains(at(40)))
        #expect(desk.decider.phones[0].told.isEmpty)
        held.answer(1, .taken)
        await waitUntil { desk.decider.phones[0].told[Self.session]?[""]?["blocked"] == at(40) }
        #expect(held.sent.count == 2)
        #expect(desk.decider.phones[0].told[Self.session]?[""]?["blocked"] == at(40))
    }

    /// The same with the answers the other way round: the late one takes the place of nothing
    /// that was told since, which would then be sent again.
    @Test func lateArrivalOfWhatIsOverHasNothingSentAgain() async throws {
        subscribe()
        block(5)
        await waitUntil { held.sent.count == 1 }
        block(40)
        await waitUntil { held.sent.count == 2 }
        held.answer(1, .taken)
        await waitUntil { desk.decider.phones[0].told[Self.session]?[""]?["blocked"] == at(40) }
        clock.set(at(45))
        held.answer(0, .taken)
        await waitUntil { desk.decider.sentAt.values.contains(at(45)) }
        #expect(desk.decider.phones[0].told[Self.session]?[""]?["blocked"] == at(40))
        clock.set(at(200))
        desk.take(.timePassed)
        #expect(desk.decider.underWay.isEmpty)
        #expect(held.sent.count == 2)
    }

    /// How the last one went was of the address before.
    @Test func anotherAddressHasNoLastMessageYet() async {
        var again = bench

        again.address = Data(repeating: 9, count: 32).base64URL
        subscribe()
        block(5)
        await waitUntil { held.sent.count == 1 }
        held.answer(0, .unknownAddress)
        await waitUntil { result() == "unknown_address" }
        #expect(subscribe(again.push()).push == CatalogPushReport())
    }

    // MARK: A sleep

    /// Whatever comes first after a sleep, here a report, the sleep is taken before it.
    @Test func sleepIsTakenBeforeWhatHappenedAfterIt() async throws {
        let slept = SleptByHand()
        let folder = try TemporaryFolder()
        let desk = PushDesk(file: CatalogFile(place: CatalogPlace(folder: folder.url.path)), sessions: [Self.session], clock: Self.moments(of: clock), timeAsleep: slept.read, log: .none)

        desk.subject = self.desk.subject
        desk.sending = held
        desk.endQuietStart()
        subscribe(to: desk)

        // Awake for all that time, it is told at once.
        slept.set(.seconds(1))
        block(5, to: desk)
        await waitUntil { held.sent.count == 1 }
        #expect(held.sent.count == 1)

        slept.set(.seconds(3_600))
        block(4_000, to: desk)
        #expect(desk.decider.underWay.isEmpty)
        clock.set(at(4_000 + PushDecider.quietAtStart / 1_000))
        desk.take(.timePassed)
        await waitUntil { held.sent.count == 2 }
        #expect(try bench.opened(held.sent[1]).began == at(4_000))
        desk.close()
    }

    /// A phone that asks right after the machine woke has nothing sent either.
    @Test func sleepIsTakenBeforeAPhoneThatAsks() async throws {
        let slept = SleptByHand()
        let folder = try TemporaryFolder()
        let desk = PushDesk(file: CatalogFile(place: CatalogPlace(folder: folder.url.path)), sessions: [Self.session], clock: Self.moments(of: clock), timeAsleep: slept.read, log: .none)

        desk.subject = self.desk.subject
        desk.sending = held
        desk.endQuietStart()
        subscribe(to: desk)
        desk.take(PushDeciderBench.mac())
        block(5, to: desk)

        // Over by the clock, and first of all the phone asks again.
        slept.set(.seconds(3_600))
        clock.set(at(4_000))
        subscribe(to: desk)
        #expect(desk.decider.underWay.isEmpty)
        #expect(desk.decider.quietUntil == at(4_000) + PushDecider.quietAtStart)
        desk.close()
    }

    // MARK: The wait

    /// Nothing happens but that time passes, by the real clock: the desk asks the decider again
    /// by itself.
    @Test func waitEndsByItself() async throws {
        let folder = try TemporaryFolder()
        let desk = PushDesk(file: CatalogFile(place: CatalogPlace(folder: folder.url.path)), sessions: [Self.session], log: .none)
        let sending = FakePushSending(.taken)

        desk.subject = self.desk.subject
        desk.sending = sending
        desk.endQuietStart()
        #expect(subscribe(bench.push(delay: 1), to: desk).status == SessionExitStatus.done)

        let now = try #require(Platform.wallClockMilliseconds())

        desk.take(.reported(session: Self.session, records: [CatalogProgramStatus(id: "", state: "blocked", app: "claude", entered: ["blocked": now + 1])]))
        #expect(sending.sent.isEmpty)
        await waitUntil(timeout: .seconds(20)) { !sending.sent.isEmpty }
        #expect(sending.sent.count == 1)
        desk.close()
    }

    // MARK: A message the person asked for

    @Test func testIsSentAtOnceAndAnsweredWithWhatCameOfIt() async throws {
        let asked = CatalogRequest.pushTest(id: 9, phone: bench.id)
        let answers: [(PushAnswer, String)] = [
            (.unknownAddress, "unknown_address"),
            (.taken, "sent"),
            (.refused("invalid"), "refused"),
            (.later(after: nil, why: "500"), "unreachable"),
            (.noCertificates, "no_certificates"),
        ]

        #expect(await desk.test(asked, revision: 5).status == CatalogReply.notApplicableStatus)
        subscribe()

        // Also while somebody is at the Mac: who asks looks at the phone.
        desk.take(PushDeciderBench.mac())

        for (answer, result) in answers {
            let sending = FakePushSending(answer)

            desk.sending = sending

            let reply = await desk.test(asked, revision: 5)

            #expect(reply.status == SessionExitStatus.done)
            #expect(reply.push?.last?.result == result)
            #expect(sending.sent.count == 1)
            #expect(try bench.opened(sending.sent[0]).kind == .test)
            #expect(try bench.opened(sending.sent[0]).id == bench.keys.secret.messageID(session: "", record: "", state: "test", began: at(0)))
        }

        #expect(desk.decider.phones[0].missingSince == nil)
        desk.sending = FakePushSending(.removed)
        #expect(await desk.test(asked, revision: 5).push?.last?.result == "removed")
        #expect(desk.decider.phones.isEmpty)
    }

    /// The agent hands the catalog over while the message is on its way: the phone asks the
    /// next one, and nothing is written any more.
    @Test func testDuringAHandOverIsAskedAgain() async {
        subscribe()

        let before = file
        let asked = Task { await desk.test(.pushTest(id: 9, phone: bench.id), revision: 5) }

        await waitUntil { held.sent.count == 1 }
        desk.close()
        held.answer(0, .removed)
        #expect(await asked.value.status == CatalogReply.handingOverStatus)
        #expect(file == before)
    }
}

/// How long the machine slept, as the test says.
private nonisolated final class SleptByHand: Sendable {
    private let time = Mutex(Duration.zero)

    var read: @Sendable () -> Duration {
        { self.time.withLock { $0 } }
    }

    func set(_ slept: Duration) {
        time.withLock { $0 = slept }
    }
}
