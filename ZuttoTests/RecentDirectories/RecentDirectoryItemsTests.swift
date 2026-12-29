//
//  RecentDirectoryItemsTests.swift
//  ZuttoTests
//

import Testing
@testable import Zutto
@testable import ZuttoClient

/// What a menu shows of the recent directories.
struct RecentDirectoryItemsTests {
    private typealias M = ListedMachineSamples

    private static func window(_ entries: [RecentDirectory]) -> WorkspacesState {
        var state = M.both()

        workspacesReduce(state: &state, action: .recentDirectories(.loaded(entries, home: "/Users/me")))

        return state
    }

    private static func titles(_ paths: String...) -> [String] {
        RecentDirectoryItem.titles(of: paths.map { RecentDirectory(path: $0) })
    }

    @Test func aDirectoryIsCalledByItsName() {
        #expect(Self.titles("/Users/me/work", "/Users/me/XCode Apps/Zutto") == ["work", "Zutto"])
    }

    @Test func directoriesOfOneNameShowWhatTellsThemApart() {
        #expect(Self.titles("/Users/me/a/api", "/Users/me/b/api", "/Users/me/web") == ["a/api", "b/api", "web"])
        #expect(Self.titles("/x/a/api", "/y/a/api", "/y/b/api") == ["x/a/api", "y/a/api", "b/api"])
        #expect(Self.titles("/a/api", "/x/a/api") == ["/a/api", "x/a/api"])
    }

    @Test func aMachinesHasItsNameAndDoesNotClashWithAnothers() {
        let directories = [
            RecentDirectory(path: "/Users/me/api"),
            RecentDirectory(machine: "Work", path: "/srv/api"),
            RecentDirectory(machine: "Work", path: "/opt/api"),
        ]

        #expect(RecentDirectoryItem.titles(of: directories) == ["api", "srv/api — Work", "opt/api — Work"])
    }

    @Test func fiveAreShownTheLastOneFirst() {
        let state = Self.window((1...7).map { RecentDirectory(path: "/Users/me/\($0)") })

        #expect(state.recentDirectoryItems.map(\.title) == ["1", "2", "3", "4", "5"])
        #expect(state.recentDirectoryItems.map(\.isEnabled) == [true, true, true, true, true])
    }

    @Test func thoseOfAMachineThatIsNotReachedAreGreyedOut() {
        var state = Self.window([RecentDirectory(machine: "Work", path: "/srv/api"), RecentDirectory(path: "/Users/me/work")])

        #expect(state.recentDirectoryItems.map(\.isEnabled) == [true, true])

        state.catalog.machines[M.mac]?.phase = .connecting

        #expect(state.recentDirectoryItems.map(\.isEnabled) == [false, true])
    }

    @Test func thoseOfAMachineThatIsSwitchedOffLeaveTheirPlaces() {
        var state = Self.window([RecentDirectory(machine: "Work", path: "/srv/api")] + (1...5).map { RecentDirectory(path: "/Users/me/\($0)") })

        #expect(state.recentDirectoryItems.first?.title == "api — Work")

        state.remotes.machines = [.sampleMac(isEnabled: false)]

        #expect(state.recentDirectoryItems.map(\.title) == ["1", "2", "3", "4", "5"])
        #expect(state.recentDirectories.entries.count == 6)
    }
}
