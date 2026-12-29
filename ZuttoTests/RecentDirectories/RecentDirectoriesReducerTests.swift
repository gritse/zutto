//
//  RecentDirectoriesReducerTests.swift
//  ZuttoTests
//

import Testing
@testable import Zutto

/// What is listed, in which order, and what of it is written.
struct RecentDirectoriesReducerTests {
    private static let home = "/Users/me"
    private static let api = RecentDirectory(machine: "Playground", path: "/srv/api")
    private static let infra = RecentDirectory(path: "/Users/me/infra")
    private static let work = RecentDirectory(path: "/Users/me/work")

    /// A list that was read, with nothing in front.
    private static func listing(_ entries: [RecentDirectory] = []) -> RecentDirectoriesState {
        var recents = RecentDirectoriesState()

        recents.phase = .kept
        recents.home = home
        recents.entries = entries

        return recents
    }

    // MARK: The file

    @Test func aFileThatWasReadIsTheList() {
        var recents = RecentDirectoriesState()

        expect(.loaded([Self.work, Self.api], home: Self.home), on: &recents) {
            $0.phase = .kept
            $0.home = Self.home
            $0.entries = [Self.work, Self.api]
        }
    }

    @Test func whatIsNeverListedIsNotTakenFromTheFileEither() {
        var recents = RecentDirectoriesState()
        let written = [RecentDirectory(path: Self.home), Self.work, RecentDirectory(path: "/"), RecentDirectory(path: "work"), Self.work, Self.api]

        expect(.loaded(written, home: Self.home), on: &recents) {
            $0.phase = .kept
            $0.home = Self.home
            $0.entries = [Self.work, Self.api]
        }
    }

    @Test func aFileThatIsLeftAloneIsNeverWritten() {
        var recents = RecentDirectoriesState()

        expect(.leftAlone(home: Self.home), on: &recents) {
            $0.phase = .leftAlone
            $0.home = Self.home
        }

        #expect(recents.follow(front: Self.work) == [.count(Self.work)])

        expect(.stayed(Self.work), on: &recents) {
            $0.isCounting = false
            $0.entries = [Self.work]
        }
    }

    // MARK: Staying

    @Test func aDirectoryThePersonStayedInIsListedFirst() {
        var recents = Self.listing([Self.api, Self.infra])

        #expect(recents.follow(front: Self.work) == [.count(Self.work)])

        expect(.stayed(Self.work), on: &recents, effects: [.save([Self.work, Self.api, Self.infra])]) {
            $0.isCounting = false
            $0.entries = [Self.work, Self.api, Self.infra]
        }
    }

    @Test func aListedOneMovesUp() {
        var recents = Self.listing([Self.api, Self.infra, Self.work])

        #expect(recents.follow(front: Self.work) == [.count(Self.work)])

        expect(.stayed(Self.work), on: &recents, effects: [.save([Self.work, Self.api, Self.infra])]) {
            $0.isCounting = false
            $0.entries = [Self.work, Self.api, Self.infra]
        }
    }

    @Test func anAnswerForWhatIsNotInFrontAnyMoreIsDropped() {
        var recents = Self.listing()

        #expect(recents.follow(front: Self.work) == [.count(Self.work)])
        #expect(recents.follow(front: Self.infra) == [.count(Self.infra)])

        expect(.stayed(Self.work), on: &recents)
    }

    @Test func onlySoManyAreKept() {
        let many = (1...RecentDirectoriesState.keptAtMost).map { RecentDirectory(path: "/Users/me/\($0)") }
        var recents = Self.listing(many)

        #expect(recents.note(Self.work) == [.save([Self.work] + many.dropLast())])
        #expect(recents.entries.count == RecentDirectoriesState.keptAtMost)
    }

    // MARK: What counts

    @Test func nothingCountsBeforeTheFileWasRead() {
        var recents = RecentDirectoriesState()

        #expect(recents.follow(front: Self.work).isEmpty)
        #expect(recents == RecentDirectoriesState())
    }

    @Test func theSameDirectoryInFrontGoesOnCounting() {
        var recents = Self.listing()

        #expect(recents.follow(front: Self.work) == [.count(Self.work)])
        #expect(recents.follow(front: Self.work).isEmpty)
        #expect(recents.isCounting)
    }

    @Test func nothingInFrontStopsTheCountOnce() {
        var recents = Self.listing()

        #expect(recents.follow(front: Self.work) == [.count(Self.work)])
        #expect(recents.follow(front: nil) == [.stopCounting])
        #expect(recents.follow(front: nil).isEmpty)
        #expect(!recents.isCounting)
    }

    @Test func theFirstOneTheHomeFolderAndTheTopOfTheDiskDoNotCount() {
        var recents = Self.listing([Self.work])

        #expect(recents.follow(front: Self.work).isEmpty)
        #expect(recents.follow(front: RecentDirectory(path: Self.home)).isEmpty)
        #expect(recents.follow(front: RecentDirectory(path: "/")).isEmpty)
        #expect(recents.follow(front: RecentDirectory(machine: "Playground", path: "/home/me")).isEmpty)
        #expect(!recents.isCounting)
    }

    @Test func thePathOfAnotherMachineIsAnotherDirectory() {
        var recents = Self.listing([Self.work])
        let theirs = RecentDirectory(machine: "Playground", path: Self.work.path)

        #expect(recents.follow(front: theirs) == [.count(theirs)])
    }
}
