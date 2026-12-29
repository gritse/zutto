//
//  ZuttoMobileAppTests.swift
//  ZuttoMobileTests
//

import Foundation
import Testing
@testable import ZuttoEngine
@testable import ZuttoMobile

/// What the app that hosts the tests is: started with `-preview`, as the scheme's test
/// action starts it, it runs on made-up data, so no test ever reads the keychain or
/// connects to a machine; and it is a Debug build that says where it was built from.
@MainActor
struct ZuttoMobileAppTests {
    @Test func appThatHostsTheTestsWasStartedForMadeUpData() {
        #expect(ProcessInfo.processInfo.arguments.contains("-preview"))
    }

    @Test func itsStoreIsTheMadeUpOne() {
        #expect(ZuttoStore.ofThisApp.isMadeUp)
    }

    /// It reaches the Zuttos of Debug builds alone, so that no build under test acts on anybody's work.
    @Test func itIsADebugBuild() {
        #expect(Bundle.main.bundleIdentifier == "com.secfolder.Zutto.debug")
        #expect(AppBuild(bundle: .main).reachesDebugAgents)
    }

    /// The build writes the commit into the app (`commit.sh`), and the engine reads it
    /// from there by the file's name. That the file says this checkout's commit is
    /// `check.sh`'s to hold, which reads the built app.
    @Test func engineReadsTheCommitTheBuildWroteIntoTheApp() throws {
        let file = try #require(Bundle.main.url(forResource: "ZuttoCommit", withExtension: "txt"))
        let written = try String(contentsOf: file, encoding: .utf8).trimmingCharacters(in: .whitespacesAndNewlines)
        let build = AppBuild(bundle: .main)

        #expect(build.commit == (written.isEmpty ? nil : written))
        #expect(build.version.wholeMatch(of: /[0-9]+(\.[0-9]+)+/) != nil)
        #expect(try #require(Int(build.number)) >= 1)
    }
}
