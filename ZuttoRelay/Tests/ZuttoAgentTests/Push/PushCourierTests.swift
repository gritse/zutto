//
//  PushCourierTests.swift
//  ZuttoAgentTests
//

import Synchronization
import Testing
@testable import ZuttoAgent
@testable import ZuttoAgentTestSupport
import ZuttoRelay
@testable import ZuttoRelayTestSupport

/// How often and how long a message is tried, and how it ends.
struct PushCourierTests {
    /// Time that passes when somebody waits for it, and is noted.
    private final class PlayedClock: Clock {
        struct Instant: InstantProtocol {
            var passed: Swift.Duration = .zero

            func advanced(by duration: Swift.Duration) -> Instant {
                Instant(passed: passed + duration)
            }

            func duration(to other: Instant) -> Swift.Duration {
                other.passed - passed
            }

            static func < (one: Instant, other: Instant) -> Bool {
                one.passed < other.passed
            }
        }

        private let state = Mutex((now: Instant(), waits: [Swift.Duration]()))

        var now: Instant {
            state.withLock { $0.now }
        }

        let minimumResolution = Swift.Duration.zero

        var waits: [Swift.Duration] {
            state.withLock { $0.waits }
        }

        func sleep(until deadline: Instant, tolerance: Swift.Duration?) async throws {
            try Task.checkCancellation()

            state.withLock { state in
                state.waits.append(state.now.duration(to: deadline))
                state.now = deadline
            }
        }
    }

    private static let later = PushAnswer.later(after: nil, why: "503 unavailable")

    /// Delivers a message, with these answers in their order.
    private static func deliver(_ sending: FakePushSending, log: LogLines = LogLines()) async -> (PushOutcome?, [Duration]) {
        let clock = PlayedClock()
        let outcome = await PushCourier(sending: sending, clock: clock, log: log.log).deliver(.sample())

        return (outcome, clock.waits)
    }

    @Test(arguments: [
        (PushAnswer.taken, PushOutcome.sent), (.unknownAddress, .unknownAddress), (.removed, .removed), (.refused("invalid"), .refused),
        (.noCertificates, .noCertificates),
    ])
    func answerThatIsFinalIsNotTriedAgain(answer: PushAnswer, outcome: PushOutcome) async {
        let sending = FakePushSending(answer)
        let (ended, waits) = await Self.deliver(sending)

        #expect(ended == outcome)
        #expect(waits == [])
        #expect(sending.sent == [.sample()])
    }

    @Test func messageIsTriedForTenMinutes() async {
        let sending = FakePushSending(Self.later)
        let (ended, waits) = await Self.deliver(sending)

        #expect(ended == .unreachable)
        #expect(waits == [5, 15, 30, 60, 120, 120, 120, 120].map { .seconds($0) })
        #expect(sending.sent.count == 9)
    }

    /// Each try is the same message, which a phone tells by its name when two arrive.
    @Test func tryThatIsTakenEndsIt() async {
        let sending = FakePushSending(Self.later, Self.later, .taken)
        let (ended, waits) = await Self.deliver(sending)

        #expect(ended == .sent)
        #expect(waits == [.seconds(5), .seconds(15)])
        #expect(sending.sent == [.sample(), .sample(), .sample()])
    }

    @Test func serversWaitComesBeforeTheUsualOne() async {
        let sending = FakePushSending(.later(after: 90, why: "429 too_many"), .later(after: 0, why: "503 unavailable"), Self.later, .taken)
        let (ended, waits) = await Self.deliver(sending)

        #expect(ended == .sent)
        #expect(waits == [.seconds(90), .seconds(1), .seconds(30)])
    }

    /// A wait that ends after the ten minutes is not begun.
    @Test func waitThatIsTooLongEndsIt() async {
        let (ended, waits) = await Self.deliver(FakePushSending(Self.later, .later(after: 596, why: "429 too_many")))

        #expect(ended == .unreachable)
        #expect(waits == [.seconds(5)])

        let (inTime, inTimeWaits) = await Self.deliver(FakePushSending(Self.later, .later(after: 595, why: "429 too_many"), .taken))

        #expect(inTime == .sent)
        #expect(inTimeWaits == [.seconds(5), .seconds(595)])
    }

    @Test func cancelledDeliveryIsGivenUp() async {
        let sending = FakePushSending(Self.later)
        let delivery = Task {
            await PushCourier(sending: sending, log: .none).deliver(.sample())
        }

        while sending.sent.isEmpty {
            await Task.yield()
        }

        delivery.cancel()

        #expect(await delivery.value == nil)
        #expect(sending.sent.count == 1)
    }

    /// What the server says of a way to the phone that was given up says nothing of the phone.
    @Test(arguments: [PushAnswer.removed, .unknownAddress, .refused("invalid"), .noCertificates, later])
    func cancelledDeliverySaysNothingElse(answer: PushAnswer) async {
        let delivery = Task {
            withUnsafeCurrentTask { $0?.cancel() }

            return await PushCourier(sending: FakePushSending(answer), log: .none).deliver(.sample())
        }

        #expect(await delivery.value == nil)
    }

    /// The server took it in the moment it was withdrawn: it did arrive.
    @Test func cancelledDeliveryThatArrivedSaysSo() async {
        let delivery = Task {
            withUnsafeCurrentTask { $0?.cancel() }

            return await PushCourier(sending: FakePushSending(.taken), log: .none).deliver(.sample())
        }

        #expect(await delivery.value == .sent)
    }

    /// However a message is printed, it does not say where a phone is reached.
    @Test func messageSaysNoAddress() {
        var dumped = ""

        dump(PushMessage.sample(), to: &dumped)

        for text in ["\(PushMessage.sample())", String(reflecting: PushMessage.sample()), "\([PushMessage.sample()])", dumped] {
            #expect(!text.contains(PushMessage.sampleAddress), "\(text)")
        }
    }

    /// The log says what went wrong, and never where a phone is reached.
    @Test func logHasNoAddress() async {
        let log = LogLines()

        _ = await Self.deliver(FakePushSending(Self.later, .refused("invalid")), log: log)

        #expect(log.lines == [
            "A message to a phone was not taken, try 1: 503 unavailable", "The push server refused a message of 2162 bytes: invalid",
        ])
    }
}
