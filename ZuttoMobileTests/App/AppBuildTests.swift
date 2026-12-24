//
//  AppBuildTests.swift
//  ZuttoMobileTests
//

import Foundation
import Testing
@testable import ZuttoClient
@testable import ZuttoMobile
import ZuttoProtocol

/// What a build of the app is, as read from a bundle, which agents each of the app's two
/// identifiers reaches, and what the app that hosts the tests says of itself.
struct AppBuildTests {
    /// The identifiers the project gives the app, which are the Mac app's.
    private static let debugIdentifier = "com.secfolder.Zutto.debug"
    private static let releaseIdentifier = "com.secfolder.Zutto"

    private static let info: [String: Any] = ["CFBundleShortVersionString": "0.1.8", "CFBundleVersion": "3"]

    @Test func buildIsReadFromTheInfoTheIdentifierAndTheCommitFile() {
        let build = AppBuild(info: Self.info, identifier: Self.releaseIdentifier, commit: "a99aeb4c+\n")

        #expect(build == AppBuild(
            version: "0.1.8",
            number: "3",
            commit: AppCommit(name: "a99aeb4c", hasChanges: true),
            kind: .release,
            catalog: .current
        ))
    }

    @Test func buildWithoutACommitFileOrWithoutACommitInItKnowsNone() {
        #expect(AppBuild(info: Self.info, identifier: Self.releaseIdentifier, commit: nil).commit == nil)
        #expect(AppBuild(info: Self.info, identifier: Self.releaseIdentifier, commit: "\n").commit == nil)
    }

    @Test func infoWithoutVersionOrNumberLeavesThemEmpty() {
        let build = AppBuild(info: [:], identifier: nil, commit: nil)

        #expect(build.version.isEmpty)
        #expect(build.number.isEmpty)
        #expect(build.kind == .release)
    }

    // Which agents a build reaches is the library's to say, from the build kind the app
    // hands it: these hold the app's two identifiers to the agents each has to reach.

    @Test func debugBuildReachesTheDebugAgents() {
        let kind = AppBuild(info: Self.info, identifier: Self.debugIdentifier, commit: nil).kind

        #expect(kind == .debug)
        #expect(AgentCommand.connect(on: .linux, of: kind).line.contains("env ZUTTO_AGENT_KIND=debug "))
        #expect(AgentCommand.connect(on: .mac, of: kind).words.first == "\"$HOME/Library/Application Support/Zutto.debug/bin/zutto-session\"")
    }

    @Test func releaseBuildReachesThePersonsAgents() {
        let kind = AppBuild(info: Self.info, identifier: Self.releaseIdentifier, commit: nil).kind

        #expect(kind == .release)
        #expect(AgentCommand.connect(on: .linux, of: kind).line.contains("env ZUTTO_AGENT_KIND= "))
        #expect(AgentCommand.connect(on: .mac, of: kind).words.first == "\"$HOME/Library/Application Support/Zutto/bin/zutto-session\"")
    }

    // The app that hosts the tests is a Debug build of this project. That its numbers are
    // the project's and its commit the checkout's is `check.sh`'s to hold, which reads
    // them from the built app: a test cannot see the project's file.

    @Test func appThatHostsTheTestsIsADebugBuildWithAVersionAndABuildNumber() throws {
        let build = AppBuild.ofThisApp

        #expect(Bundle.main.bundleIdentifier == Self.debugIdentifier)
        #expect(build.kind == .debug)
        #expect(build.catalog == CatalogVersion.current)
        #expect(build.version.wholeMatch(of: /[0-9]+(\.[0-9]+)+/) != nil)
        #expect(try #require(Int(build.number)) >= 1)
    }

    @Test func appThatHostsTheTestsReadsItsCommitFromTheFileInItsBundle() throws {
        let file = try #require(Bundle.main.url(forResource: "ZuttoCommit", withExtension: "txt"))
        let written = try String(contentsOf: file, encoding: .utf8)

        #expect(AppBuild.ofThisApp.commit == AppCommit(written: written))
    }
}
