//
//  PushPhoneTests.swift
//  ZuttoPushTests
//

import Foundation
import Testing
@testable import ZuttoPush

/// What a phone does with a message: finds the keys it is for, opens it, tells one that
/// comes again, and decides what is shown.
struct PushPhoneTests {
    /// When the messages of the test values were made.
    private static let made = 1_798_570_000_000

    private static let hour = 3_600_000

    private let keys = PushKeys()
    private let machine: PushShared.Machine
    private let shared: PushShared

    init() {
        machine = PushShared.Machine(machine: "5B1D2C3E-4F5A-4B6C-8D7E-9F0A1B2C3D4E", name: "Studio", reached: "as before", address: .random(), keys: keys)
        shared = PushShared(
            device: PushShared.Device(id: UUID(), secret: .random()),
            machines: [PushShared.Machine(machine: "other", name: "Workshop", reached: "as before", address: .random(), keys: PushKeys()), machine]
        )
    }

    /// What a notification comes with, read as the system reads it.
    private static func payload(phone: String, body: String, version: String = "1") throws -> [AnyHashable: Any] {
        let text = #"{"aps":{"alert":{"body":"Something needs you.","title":"Zutto"},"mutable-content":1,"sound":"default"},"m":""# + body
            + #"","s":""# + phone + #"","v":"# + version + "}"

        return try #require(JSONSerialization.jsonObject(with: Data(text.utf8)) as? [String: Any])
    }

    private func payload(_ content: PushContent) throws -> [AnyHashable: Any] {
        try Self.payload(phone: keys.phone.uuidString, body: content.sealed(for: keys.recipient).base64URL)
    }

    private func content(
        _ kind: PushKind = .blocked, id: String = "one", at: Int = made, tab: String? = "fix login", workspace: String? = "api", waiting: Int? = 1
    ) -> PushContent {
        PushContent(id: id, at: at, kind: kind, session: "8F3A", tab: tab, workspaceName: workspace, waiting: waiting)
    }

    /// What is shown of a content by a phone that saw nothing before.
    private func shown(_ content: PushContent) throws -> PushNotice? {
        var seen = PushSeen()
        var waiting = PushWaiting()

        guard case .notice(let notice) = try PushShowing.of(payload(content), with: shared, seen: &seen, waiting: &waiting, now: Self.made) else {
            return nil
        }

        return notice
    }

    // MARK: The envelope

    @Test func everyMessageOfTheTestValuesIsOpenedThroughItsEnvelope() throws {
        for message in PushVectors.all.messages {
            let one = try #require(PushVectors.all.cases.first { $0.name == message.name })
            let keys = try one.keys
            let shared = PushShared(machines: [PushShared.Machine(machine: "m", name: "Studio", reached: "as before", address: .random(), keys: keys)])
            let payload = try Self.payload(phone: one.phone.uuidString, body: message.body)
            let envelope = try #require(PushEnvelope(payload))
            var seen = PushSeen()
            var waiting = PushWaiting()

            #expect(envelope.phone == one.phone)
            #expect(try PushSeal.open(envelope.body, with: keys) == one.filled)

            guard case .notice(let notice) = PushShowing.of(payload, with: shared, seen: &seen, waiting: &waiting, now: Self.made + 1) else {
                Issue.record("\(message.name), sealed by \(message.sealedBy), is not shown")

                continue
            }

            #expect(notice.machine == "Studio")
            #expect(seen.ids == ["AAECAwQFBgcICQoLDA0ODw"])
        }
    }

    @Test(arguments: PushVectors.all.mustFail)
    func whatMustNotOpenLeavesTheHarmlessText(wrong: PushVectors.MustFail) throws {
        let keys = try PushKeys(
            phone: #require(UUID(uuidString: wrong.phone)),
            privateKey: #require(Data(base64URL: wrong.phonePrivateKey)),
            secret: #require(PushSecret(text: wrong.secret))
        )
        let shared = PushShared(machines: [PushShared.Machine(machine: "m", name: "Studio", reached: "as before", address: .random(), keys: keys)])
        var seen = PushSeen()
        var waiting = PushWaiting()
        let showing = try PushShowing.of(Self.payload(phone: wrong.phone, body: wrong.body), with: shared, seen: &seen, waiting: &waiting, now: Self.made)

        // An id in lowercase is the same UUID here, so that message is a good one.
        guard wrong.phone == keys.phone.uuidString else {
            #expect(showing != .asItCame(hasSound: true))

            return
        }

        #expect(showing == .asItCame(hasSound: true))
        #expect(seen == PushSeen())
    }

    @Test(arguments: [
        ("2BC6B56C-B398-40EF-99D6-A42880978A87", "AQ", "2"),
        ("2BC6B56C-B398-40EF-99D6-A42880978A87", "AQ", "\"1\""),
        ("2BC6B56C-B398-40EF-99D6-A42880978A87", "AQ==", "1"),
        ("no id", "AQ", "1"),
    ])
    func whatIsNoEnvelopeOfThisVersionIsNone(phone: String, body: String, version: String) throws {
        #expect(try PushEnvelope(Self.payload(phone: phone, body: body, version: version)) == nil)
        #expect(try PushEnvelope(Self.payload(phone: "2BC6B56C-B398-40EF-99D6-A42880978A87", body: "AQ")) != nil)
        #expect(PushEnvelope(["aps": ["alert": "Something needs you."]]) == nil)
        #expect(PushEnvelope([:]) == nil)
    }

    // MARK: What is shown

    @Test func eachKindHasItsSentence() throws {
        #expect(try shown(content(.blocked))?.sentence == .needsYou(others: 0))
        #expect(try shown(content(.error))?.sentence == .failed)
        #expect(try shown(content(.done))?.sentence == .finished)
        #expect(try shown(content(.test))?.sentence == .test)
        #expect(try shown(content(PushKind(rawValue: "sleeping")))?.sentence == .news)
    }

    @Test(arguments: [(nil, 0), (Int.min, 0), (0, 0), (1, 0), (2, 1), (3, 2)] as [(Int?, Int)])
    func theOthersThatWaitAreCountedWithoutThisOne(waiting: Int?, others: Int) throws {
        #expect(try shown(content(waiting: waiting))?.sentence == .needsYou(others: others))
    }

    @Test func aNoticeNamesTheMachineAsThePhoneDoes() throws {
        let notice = try #require(try shown(content()))

        #expect(notice.tab == "fix login")
        #expect(notice.workspace == "api")
        #expect(notice.machine == "Studio")
        #expect(notice.thread == machine.machine)
        #expect(notice.hasSound)
    }

    @Test func aNameIsOneLineOrNone() throws {
        #expect(try shown(content(tab: " two\n\nlines\t", workspace: " \n"))?.tab == "two lines")
        #expect(try shown(content(tab: " two\n\nlines\t", workspace: " \n"))?.workspace == nil)
        #expect(try shown(content(tab: nil, workspace: nil))?.tab == nil)
    }

    @Test func withoutKeysTheHarmlessTextStays() throws {
        var seen = PushSeen()
        var waiting = PushWaiting()
        let payload = try payload(content())

        #expect(PushShowing.of(payload, with: nil, seen: &seen, waiting: &waiting, now: Self.made) == .asItCame(hasSound: true))
        #expect(PushShowing.of(payload, with: PushShared(), seen: &seen, waiting: &waiting, now: Self.made) == .asItCame(hasSound: true))
        #expect(PushShowing.of([:], with: shared, seen: &seen, waiting: &waiting, now: Self.made) == .asItCame(hasSound: true))
        #expect(seen == PushSeen())
    }

    // MARK: A message that comes again

    @Test func aMessageThatComesAgainWithinTheHourIsShownWithoutASound() throws {
        var seen = PushSeen()
        var waiting = PushWaiting()
        let payload = try payload(content())

        guard case .notice(let first) = PushShowing.of(payload, with: shared, seen: &seen, waiting: &waiting, now: Self.made),
              case .notice(let second) = PushShowing.of(payload, with: shared, seen: &seen, waiting: &waiting, now: Self.made + Self.hour - 1)
        else {
            Issue.record("one of the two is not shown")

            return
        }

        #expect(first.hasSound)
        #expect(!second.hasSound)
        #expect(first.sentence == second.sentence)
        #expect(PushShowing.of(payload, with: shared, seen: &seen, waiting: &waiting, now: Self.made + Self.hour) == .asItCame(hasSound: false))
    }

    @Test func aMessageOlderThanADayIsNotShown() throws {
        var seen = PushSeen()
        var waiting = PushWaiting()

        #expect(seen.take(content(), now: Self.made + 24 * Self.hour) == .tooOld(wasSeen: false))
        #expect(seen == PushSeen())
        #expect(seen.take(content(), now: Self.made + 24 * Self.hour - 1) == .news)
        #expect(seen.take(content(), now: Self.made + 24 * Self.hour) == .tooOld(wasSeen: true))
        #expect(try PushShowing.of(payload(content()), with: shared, seen: &seen, waiting: &waiting, now: Self.made + 24 * Self.hour) == .asItCame(hasSound: false))
    }

    /// The clocks of a machine and a phone differ.
    @Test func aMessageFromAClockThatIsAheadIsNews() {
        var seen = PushSeen()

        #expect(seen.take(content(at: Self.made + 48 * Self.hour), now: Self.made) == .news)
        #expect(seen.take(content(id: "two", at: .max), now: Self.made) == .news)
        #expect(seen.take(content(id: "three", at: .min), now: Self.made) == .tooOld(wasSeen: false))
    }

    @Test func theLastTwoHundredAreRemembered() {
        var seen = PushSeen()

        for number in 0...PushSeen.limit {
            #expect(seen.take(content(id: "\(number)"), now: Self.made) == .news)
        }

        #expect(seen.ids.count == PushSeen.limit)
        #expect(seen.take(content(id: "1"), now: Self.made) == .again)
        #expect(seen.take(content(id: "0"), now: Self.made) == .news)
    }

    @Test func whatWasSeenIsReadAsItWasWritten() throws {
        var seen = PushSeen()

        _ = seen.take(content(id: "one"), now: Self.made)
        _ = seen.take(content(id: "two"), now: Self.made)

        #expect(try String(decoding: #require(seen.bytes), as: UTF8.self) == #"{"format":1,"ids":["one","two"]}"#)
        #expect(PushSeen(reading: seen.bytes) == seen)
    }

    @Test(arguments: ["", "no JSON", "{}", #"{"format":2,"ids":["one"]}"#, #"{"format":1,"ids":"one"}"#])
    func aFileThatCannotBeReadSaysNothing(text: String) {
        #expect(PushSeen(reading: Data(text.utf8)) == PushSeen())
        #expect(PushSeen(reading: nil) == PushSeen())
    }

    // MARK: The number on the icon

    /// What a phone with these machines makes of a message.
    private func badge(_ content: PushContent, waiting: inout PushWaiting, seen: inout PushSeen, now: Int = made) throws -> Int? {
        guard case .notice(let notice) = try PushShowing.of(payload(content), with: shared, seen: &seen, waiting: &waiting, now: now) else {
            return nil
        }

        return notice.badge
    }

    @Test func theNumberIsTheSumOverAllMachines() throws {
        var waiting = PushWaiting()
        var seen = PushSeen()
        let other = shared.machines[0].phone

        waiting.take([other: 2], among: [other, keys.phone], now: Self.made)

        #expect(try badge(content(id: "one", waiting: 1), waiting: &waiting, seen: &seen) == 3)
        #expect(try badge(content(id: "two", at: Self.made + 1, waiting: 4), waiting: &waiting, seen: &seen) == 6)
        #expect(try badge(content(.done, id: "three", at: Self.made + 2, waiting: 0), waiting: &waiting, seen: &seen) == 2)
        #expect(waiting.sum(among: [other]) == 2)
    }

    /// One that was made before another arrives behind it: it is shown, and is no news of how
    /// many wait.
    @Test func anOlderMessageOfTheMachineLeavesTheNumber() throws {
        var waiting = PushWaiting()
        var seen = PushSeen()

        #expect(try badge(content(id: "new", at: Self.made, waiting: 1), waiting: &waiting, seen: &seen) == 1)
        #expect(try badge(content(id: "old", at: Self.made - 1, waiting: 5), waiting: &waiting, seen: &seen) == nil)
        #expect(waiting.sum(among: [keys.phone]) == 1)
    }

    @Test func whatIsNoNewsLeavesTheNumber() throws {
        var waiting = PushWaiting()
        var seen = PushSeen()

        #expect(try badge(content(waiting: 2), waiting: &waiting, seen: &seen) == 2)

        let before = waiting

        // The same message again, one that is too old, and one without a number.
        #expect(try badge(content(waiting: 2), waiting: &waiting, seen: &seen) == nil)
        #expect(try badge(content(id: "old", waiting: 7), waiting: &waiting, seen: &seen, now: Self.made + 25 * Self.hour) == nil)
        #expect(try badge(content(.test, id: "test", at: Self.made + 1, waiting: nil), waiting: &waiting, seen: &seen) == nil)

        // And the harmless text.
        #expect(PushShowing.of([:], with: shared, seen: &seen, waiting: &waiting, now: Self.made) == .asItCame(hasSound: true))
        #expect(waiting == before)
    }

    /// The app sees the list. What a message says later counts again, whichever clock is ahead.
    @Test func theAppKnowsBetterUntilTheNextMessage() throws {
        var waiting = PushWaiting()
        var seen = PushSeen()

        _ = try badge(content(id: "one", waiting: 3), waiting: &waiting, seen: &seen)
        waiting.take([keys.phone: 0], among: [keys.phone], now: Self.made)
        #expect(waiting.sum(among: [keys.phone]) == 0)

        #expect(try badge(content(id: "late", at: Self.made - 1, waiting: 3), waiting: &waiting, seen: &seen) == nil)
        #expect(try badge(content(id: "two", at: Self.made + 1, waiting: 1), waiting: &waiting, seen: &seen) == 1)
    }

    /// A machine whose clock was days ahead, and was set right.
    @Test func aTimeFarAheadKeepsNothingOut() throws {
        var waiting = PushWaiting()
        var seen = PushSeen()

        #expect(try badge(content(id: "ahead", at: Self.made + 48 * Self.hour, waiting: 5), waiting: &waiting, seen: &seen) == 5)
        #expect(try badge(content(id: "right", waiting: 1), waiting: &waiting, seen: &seen) == 1)
    }

    @Test func aMachineThatIsNotThereAnyMoreDoesNotCount() {
        let (one, two, three) = (UUID(), UUID(), UUID())
        var waiting = PushWaiting()

        waiting.take([one: 1, two: 2, three: 4], among: [one, two], now: Self.made)
        #expect(waiting.sum(among: [one, two, three]) == 3)
        #expect(waiting.sum(among: [two]) == 2)

        waiting.take([:], among: [two], now: Self.made)
        #expect(waiting.sum(among: [one, two]) == 2)

        waiting.take([:], among: [], now: Self.made)
        #expect(waiting == PushWaiting())
    }

    @Test(arguments: [(-3, 0), (Int.min, 0), (Int.max, PushWaiting.most)])
    func aNumberThatCannotBeIsBroughtIntoItsRange(said: Int, taken: Int) throws {
        var waiting = PushWaiting()
        var seen = PushSeen()

        #expect(try badge(content(waiting: said), waiting: &waiting, seen: &seen) == taken)
    }

    /// When the phone heard a number last, by its own clock, whoever said it. The same number
    /// is not written again within the hour.
    @Test func whenANumberWasHeardIsKept() throws {
        var waiting = PushWaiting()
        var seen = PushSeen()
        let phone = keys.phone.uuidString

        _ = try badge(content(waiting: 2), waiting: &waiting, seen: &seen, now: Self.made + 7)
        #expect(waiting.machines[phone]?.heard == Self.made + 7)

        waiting.take([keys.phone: 2], among: [keys.phone], now: Self.made + 8)
        #expect(waiting.machines[phone]?.heard == Self.made + 7)

        waiting.take([keys.phone: 1], among: [keys.phone], now: Self.made + 9)
        #expect(waiting.machines[phone]?.heard == Self.made + 9)

        waiting.take([keys.phone: 1], among: [keys.phone], now: Self.made + 9 + Self.hour)
        #expect(waiting.machines[phone]?.heard == Self.made + 9 + Self.hour)

        // The clock was set back.
        waiting.take([keys.phone: 1], among: [keys.phone], now: Self.made)
        #expect(waiting.machines[phone]?.heard == Self.made)
        #expect(waiting.machines[phone]?.at == Self.made)
    }

    /// A machine that was switched off does not keep its number on the icon for ever.
    @Test func aNumberCountsForADayWithoutItsMachine() throws {
        var waiting = PushWaiting()
        var seen = PushSeen()
        let other = shared.machines[0].phone
        let phones = [other, keys.phone]
        let day = 24 * Self.hour

        _ = try badge(content(id: "one", waiting: 2), waiting: &waiting, seen: &seen)
        waiting.take([other: 1], among: phones, now: Self.made)

        waiting.take([:], among: phones, now: Self.made + day - 1)
        #expect(waiting.sum(among: phones) == 3)

        // The one that is connected counts, however long its number stands.
        waiting.take([other: 1], among: phones, now: Self.made + day)
        #expect(waiting.sum(among: phones) == 1)

        // Back again, by a message or in its list.
        #expect(try badge(content(id: "two", at: Self.made + day + 1, waiting: 2), waiting: &waiting, seen: &seen, now: Self.made + day + 1) == 3)
        waiting.take([:], among: phones, now: Self.made + 2 * day + 1)
        #expect(waiting.sum(among: phones) == 0)
        waiting.take([keys.phone: 2], among: phones, now: Self.made + 2 * day + 2)
        #expect(waiting.sum(among: phones) == 2)
    }

    /// One that was kept without a time counts from the first opening, and one by a clock that
    /// was set back from now.
    @Test(arguments: [nil, 5_000])
    func aNumberWithoutAUsableTimeCountsFromNow(heard: Int?) {
        let time = heard.map { ",\"heard\":\($0)" } ?? ""
        let phone = UUID()
        var waiting = PushWaiting(reading: Data("{\"format\":1,\"machines\":{\"\(phone.uuidString)\":{\"count\":2\(time)}}}".utf8))

        waiting.take([:], among: [phone], now: 1_000)
        #expect(waiting.sum(among: [phone]) == 2)
        #expect(waiting.machines[phone.uuidString]?.heard == 1_000)

        waiting.take([:], among: [phone], now: 1_000 + PushWaiting.longestHeard)
        #expect(waiting.sum(among: [phone]) == 0)
    }

    @Test func theNumbersAreReadAsTheyWereWritten() throws {
        let phone = try #require(UUID(uuidString: "2BC6B56C-B398-40EF-99D6-A42880978A87"))
        var waiting = PushWaiting()

        let isTaken = waiting.take(content(waiting: 2), from: phone, now: Self.made)

        #expect(isTaken)
        #expect(try String(decoding: #require(waiting.bytes), as: UTF8.self)
            == #"{"format":1,"machines":{"2BC6B56C-B398-40EF-99D6-A42880978A87":{"at":1798570000000,"count":2,"heard":1798570000000}}}"#)
        #expect(PushWaiting(reading: waiting.bytes) == waiting)
        #expect(PushWaiting(reading: Data(#"{"format":1,"machines":{"2BC6B56C-B398-40EF-99D6-A42880978A87":{"count":2}}}"#.utf8)).sum(among: [phone]) == 2)
        #expect(PushWaiting(reading: Data(#"{"format":2,"machines":{}}"#.utf8)) == PushWaiting())
        #expect(PushWaiting(reading: nil) == PushWaiting())
    }

    // MARK: What the phone keeps

    @Test func whatIsSharedIsReadAsItWasWritten() throws {
        let encoder = JSONEncoder()

        #expect(try PushShared(reading: encoder.encode(shared)) == shared)
        #expect(try PushShared(reading: encoder.encode(PushShared())) == PushShared())
        #expect(PushShared(reading: Data(#"{"format":1,"leaving":[],"machines":[],"later":true}"#.utf8)) == PushShared())
        #expect(PushShared(reading: Data(#"{"format":2,"leaving":[],"machines":[]}"#.utf8)) == nil)
        #expect(PushShared(reading: Data(#"{"format":1}"#.utf8)) == nil)
        #expect(PushShared(reading: Data()) == nil)
    }

    @Test func aBrokenKeyOpensNothing() throws {
        let encoder = JSONEncoder()
        let text = try String(decoding: encoder.encode(shared), as: UTF8.self)
        let broken = text.replacingOccurrences(of: machine.key.base64URL, with: "AAEC")
        let read = try #require(PushShared(reading: Data(broken.utf8)))
        var seen = PushSeen()
        var waiting = PushWaiting()

        #expect(read.machine(phone: keys.phone)?.keys == nil)
        #expect(try PushShowing.of(payload(content()), with: read, seen: &seen, waiting: &waiting, now: Self.made) == .asItCame(hasSound: true))
        #expect(PushShared(reading: Data(text.replacingOccurrences(of: machine.address.text, with: "AAEC").utf8)) == nil)
    }

    /// Worked out by another program: `base64url(sha256(phone + topic))` of the first of the
    /// test values' names.
    @Test func aNoticesNameIsTheOneTheServerGivesApple() throws {
        let names = try #require(PushVectors.all.names.first)
        let phone = try #require(UUID(uuidString: "2BC6B56C-B398-40EF-99D6-A42880978A87"))
        let keys = try PushKeys(phone: phone, privateKey: PushKeys().privateKeyBytes, secret: #require(PushSecret(text: names.secret)))

        #expect(keys.noticeID(session: names.session) == "V17zKaRnKlHt9L3z38BOs1Hk8uZ0GLkkiBy5bd8sZl8")
    }
}
