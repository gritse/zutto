//
//  PhoneRetryTests.swift
//  ZuttoEngineTests
//

import Testing
@testable import ZuttoClient
@testable import ZuttoEngine
@testable import ZuttoProtocol

/// The waits before a machine whose agent was not reached is tried again by itself,
/// which are the shared library's (`CatalogRetry`) with a longest wait the app says:
/// the Mac's two minutes where nothing is said, as before, and a quarter of a minute
/// on the phone. And that what was asked is given up after about two minutes of
/// tries whatever the longest wait is.
struct PhoneRetryTests {
    private static let machine = CatalogMachine.machine("5B1D2C3E-4F5A-4B6C-8D7E-9F0A1B2C3D4E")
    private static let phone = CatalogState.phonesLongestWait

    private static func seconds(_ durations: [Duration]) -> [Double] {
        durations.map { $0 / .seconds(1) }
    }

    // MARK: The waits

    @Test func thePhoneWaitsAQuarterOfAMinuteAtMost() {
        #expect(Self.phone == .seconds(15))
        #expect(CatalogState(ofThePhone: "this run").longestWait == .seconds(15))

        let waits = (0...9).map { CatalogRetry.wait(afterTries: $0, longest: Self.phone) }

        #expect(Self.seconds(waits) == [0.5, 1, 2, 4, 8, 15, 15, 15, 15, 15])
    }

    /// An app that says nothing has the waits there were, each of them.
    @Test func anAppThatSaysNothingWaitsAsBefore() {
        #expect(CatalogState(zutto: "this run").longestWait == CatalogRetry.longestWait)
        #expect(CatalogRetry.longestWait == .seconds(120))

        let waits = (0...12).map { CatalogRetry.wait(afterTries: $0, longest: CatalogRetry.longestWait) }

        #expect(waits == (0...12).map(CatalogRetry.wait(afterTries:)))
        #expect(Self.seconds(waits) == [0.5, 1, 2, 4, 8, 16, 32, 64, 120, 120, 120, 120, 120])
    }

    /// A longest wait below the first one, or none, never makes a try wait less
    /// than the first does.
    @Test(arguments: [Duration.zero, .milliseconds(100), .seconds(-5)])
    func noWaitIsShorterThanTheFirst(longest: Duration) {
        for tries in 0...5 {
            #expect(CatalogRetry.wait(afterTries: tries, longest: longest) == CatalogRetry.firstWait)
        }
    }

    // MARK: What was asked is given up after about two minutes

    /// With the waits there were, it is given up exactly where it was: at each try
    /// that waits the two minutes, the first of which comes 127.5 s after the first
    /// try failed.
    @Test func withTheWaitsThereWereItIsGivenUpWhereItWas() {
        for tries in 0...40 {
            let wasGivenUp = CatalogRetry.wait(afterTries: tries) == CatalogRetry.longestWait

            #expect(CatalogRetry.givesUpWhatWasAsked(afterTries: tries, longest: CatalogRetry.longestWait) == wasGivenUp, "after \(tries) tries")
        }
    }

    /// With shorter waits it takes more tries, and about two minutes all the same:
    /// never sooner than the two minutes, and no later than one longest wait after.
    @Test(arguments: [Duration.seconds(5), .seconds(10), .seconds(15), .seconds(30), .seconds(60), .seconds(120), .seconds(600)])
    func whateverTheLongestWaitItIsGivenUpAfterAboutTwoMinutes(longest: Duration) throws {
        let first = try #require((0...1000).first { CatalogRetry.givesUpWhatWasAsked(afterTries: $0, longest: longest) })
        let waited = (0..<first).reduce(Duration.zero) { $0 + CatalogRetry.wait(afterTries: $1, longest: longest) }
        let before = waited - CatalogRetry.wait(afterTries: first - 1, longest: longest)

        #expect(waited >= CatalogRetry.askedAgainFor)
        #expect(before < CatalogRetry.askedAgainFor)

        // Once it is given up, it stays so for every try after it.
        #expect((first...(first + 50)).allSatisfy { CatalogRetry.givesUpWhatWasAsked(afterTries: $0, longest: longest) })
    }

    /// On the phone that is the thirteenth try in a row, 120.5 s after the first
    /// failed: what was asked is asked again at the twelve before it, and given up
    /// then.
    @Test func thePhoneGivesUpWhatWasAskedAtTheThirteenthTry() throws {
        let first = try #require((0...100).first { CatalogRetry.givesUpWhatWasAsked(afterTries: $0, longest: Self.phone) })
        let waited = (0..<first).reduce(Duration.zero) { $0 + CatalogRetry.wait(afterTries: $1, longest: Self.phone) }

        #expect(first == 12)
        #expect(waited == .milliseconds(120_500))
    }

    /// Through the reducer, as an agent's follower tells it: a machine that is not
    /// reached keeps what was asked while its tries come to less than two minutes,
    /// and waits a quarter of a minute, not two, when it gives it up.
    @Test func theReducerKeepsWhatWasAskedForTwoMinutesOfThePhonesTries() {
        var catalog = CatalogState(ofThePhone: "this run")
        var followed = MachineCatalog()

        followed.pending = [7: .rename(id: 7, session: "S", to: "a name")]
        catalog.machines[Self.machine] = followed

        var waits: [Duration] = []

        for tries in 0..<12 {
            let changes = catalogReduce(catalog: &catalog, action: .unreachable(Self.machine, .notReached("noAnswer")))

            #expect(catalog.machines[Self.machine]?.pending.keys.sorted() == [7], "after \(tries) tries")
            #expect(catalog.machines[Self.machine]?.retries == tries + 1)

            if case .retryLater(_, let wait) = changes.effects.first {
                waits.append(wait)
            }
        }

        #expect(Self.seconds(waits) == [0.5, 1, 2, 4, 8, 15, 15, 15, 15, 15, 15, 15])

        let changes = catalogReduce(catalog: &catalog, action: .unreachable(Self.machine, .notReached("noAnswer")))

        #expect(catalog.machines[Self.machine]?.pending.isEmpty == true)
        #expect(changes.effects == [.retryLater(Self.machine, after: .seconds(15))])
    }

    /// The same with the waits there were: given up at the ninth try, which waits
    /// two minutes, as before.
    @Test func theReducerGivesUpWhereItDidWithTheWaitsThereWere() {
        var catalog = CatalogState(zutto: "this run")
        var followed = MachineCatalog()

        followed.pending = [7: .rename(id: 7, session: "S", to: "a name")]
        catalog.machines[Self.machine] = followed

        for tries in 0..<8 {
            _ = catalogReduce(catalog: &catalog, action: .unreachable(Self.machine, .notReached("noAnswer")))

            #expect(catalog.machines[Self.machine]?.pending.keys.sorted() == [7], "after \(tries) tries")
        }

        let changes = catalogReduce(catalog: &catalog, action: .unreachable(Self.machine, .notReached("noAnswer")))

        #expect(catalog.machines[Self.machine]?.pending.isEmpty == true)
        #expect(changes.effects == [.retryLater(Self.machine, after: .seconds(120))])
    }

    /// A hand-over gives nothing up, on the phone either: it waits its moment.
    @Test func aHandOverGivesNothingUp() {
        var catalog = CatalogState(ofThePhone: "this run")
        var followed = MachineCatalog()

        followed.pending = [7: .rename(id: 7, session: "S", to: "a name")]
        followed.retries = 40
        catalog.machines[Self.machine] = followed

        let changes = catalogReduce(catalog: &catalog, action: .unreachable(Self.machine, .handingOver))

        #expect(catalog.machines[Self.machine]?.pending.keys.sorted() == [7])
        #expect(changes.effects == [.retryLater(Self.machine, after: CatalogRetry.handOverWait)])
    }
}
