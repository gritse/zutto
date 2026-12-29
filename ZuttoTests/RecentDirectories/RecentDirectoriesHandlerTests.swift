//
//  RecentDirectoriesHandlerTests.swift
//  ZuttoTests
//

import Testing
@testable import Zutto
@testable import ZuttoClient
@testable import ZuttoRelayTestSupport

/// The clock of the recent directories, on a fake time, and what it makes of the file.
@MainActor
struct RecentDirectoriesHandlerTests {
    private static let infra = RecentDirectory(path: "/Users/me/infra")
    private static let work = RecentDirectory(path: "/Users/me/work")

    /// What the handler answered, in order.
    private final class Answers {
        var actions: [RecentDirectoriesAction] = []
    }

    private let store = InMemoryRecentDirectoriesStore()
    private let timing = FakeRetryTiming()
    private let answers = Answers()
    private let handler: RecentDirectoriesHandler

    init() {
        let answers = answers

        handler = RecentDirectoriesHandler(store: store, timing: timing)
        handler.onAction = { answers.actions.append($0) }
    }

    private func count(_ directory: RecentDirectory) async {
        let before = timing.waits.count

        handler.execute(.count(directory))
        await waitUntil(timeout: .seconds(30)) { timing.waits.count == before + 1 && timing.waiting == 1 }
    }

    private func stop() async {
        handler.execute(.stopCounting)
        await waitUntil(timeout: .seconds(30)) { timing.waiting == 0 }
    }

    // MARK: Counting

    @Test func aDirectoryIsToldAfterTenSeconds() async {
        await count(Self.work)
        #expect(timing.waits == [.seconds(10)])

        timing.elapse(.seconds(10))
        await waitUntil(timeout: .seconds(30)) { !answers.actions.isEmpty }

        #expect(answers.actions == [.stayed(Self.work)])
        #expect(timing.waiting == 0)
    }

    @Test func severalVisitsAddUp() async {
        await count(Self.work)
        timing.elapse(.seconds(6))
        await count(Self.infra)
        timing.elapse(.seconds(3))
        await stop()
        timing.elapse(.seconds(60))
        await count(Self.work)

        #expect(timing.waits == [.seconds(10), .seconds(10), .seconds(4)])

        timing.elapse(.seconds(4))
        await waitUntil(timeout: .seconds(30)) { !answers.actions.isEmpty }

        #expect(answers.actions == [.stayed(Self.work)])
    }

    @Test func oneThatWasToldStartsAgain() async {
        await count(Self.work)
        timing.elapse(.seconds(10))
        await waitUntil(timeout: .seconds(30)) { !answers.actions.isEmpty }
        await count(Self.work)

        #expect(timing.waits == [.seconds(10), .seconds(10)])
    }

    @Test func nothingWaitsOnceTheCountWasStopped() async {
        await count(Self.work)
        await stop()
        timing.elapse(.seconds(60))

        #expect(timing.waiting == 0)
        #expect(answers.actions.isEmpty)
    }

    @Test func theTimeTheMacSleptDoesNotCount() async {
        await count(Self.work)
        timing.elapse(.seconds(8 * 3600))
        await waitUntil(timeout: .seconds(30)) { timing.waits.count == 2 && timing.waiting == 1 }

        #expect(answers.actions.isEmpty)
        #expect(timing.waits == [.seconds(10), .seconds(10)])

        timing.elapse(.seconds(10))
        await waitUntil(timeout: .seconds(30)) { !answers.actions.isEmpty }

        #expect(answers.actions == [.stayed(Self.work)])
    }

    @Test func whatWasCountedCanBeForgottenForOneDirectoryOrForAll() async {
        for forget in [RecentDirectoriesEffect.forgetStay(in: Self.work), .forgetStays] {
            await count(Self.work)
            timing.elapse(.seconds(6))
            await stop()
            handler.execute(forget)
            await count(Self.work)

            #expect(timing.waits.last == .seconds(10))

            await stop()
        }
    }

    @Test func onlyTheDirectoriesVisitedLastAreRemembered() {
        var stays = DirectoryStays()

        for number in 0...DirectoryStays.rememberedAtMost {
            stays.add(.seconds(1), in: RecentDirectory(path: "/\(number)"))
        }

        #expect(stays.time(in: RecentDirectory(path: "/0")) == .zero)
        #expect(stays.time(in: RecentDirectory(path: "/1")) == .seconds(1))
    }

    // MARK: The panel and the old view

    @Test func aPickedPathIsChosenWithItsLinksFollowed() async {
        store.links = ["/tmp/build/": "/private/tmp/build"]
        handler.execute(.resolve(path: "/tmp/build/"))
        await waitUntil(timeout: .seconds(30)) { !answers.actions.isEmpty }

        #expect(answers.actions == [.chosen(RecentDirectory(path: "/private/tmp/build"))])
    }

    @Test func aDirectoryThatIsLookedForIsToldOnlyWhenItIsGone() async {
        store.gone = [Self.infra.path]
        handler.execute(.lookFor(Self.work))
        handler.execute(.lookFor(Self.infra))
        await waitUntil(timeout: .seconds(30)) { !answers.actions.isEmpty }

        #expect(answers.actions == [.notThere(Self.infra)])
    }

    // MARK: The file

    @Test func whatWasSavedIsToldWithTheHomeFolder() {
        store.directories = [Self.work]
        handler.execute(.load)

        #expect(answers.actions == [.loaded([Self.work], home: "/Users/me")])
    }

    @Test func aDamagedFileIsAnEmptyList() {
        store.error = .unreadable(reason: "no JSON")
        handler.execute(.load)

        #expect(answers.actions == [.loaded([], home: "/Users/me")])
    }

    @Test func aFileThatCannotBeOpenedIsLeftAlone() {
        store.error = .inaccessible(reason: "newer")
        handler.execute(.load)

        #expect(answers.actions == [.leftAlone(home: "/Users/me")])
    }

    @Test func theDirectoriesAreSaved() {
        handler.execute(.save([Self.infra]))

        #expect(store.calls == [.save([Self.infra])])
    }
}
