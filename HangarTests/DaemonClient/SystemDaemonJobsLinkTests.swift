//
//  SystemDaemonJobsLinkTests.swift
//  HangarTests
//

import Foundation
import Testing
@testable import Hangar
@testable import HangarRelay
@testable import HangarRelayTestSupport

/// The stable link beside copies in a folder of the test's: pointed at a copy, it says
/// which; leading to a copy that is gone, or to no copy, it says none.
@MainActor
struct SystemDaemonJobsLinkTests {
    private static let build = ProgramBuild(text: String(repeating: "a", count: 40))

    private func jobs(in folder: TemporaryFolder) -> SystemDaemonJobs {
        SystemDaemonJobs(source: "/nowhere", build: .tests, agents: folder.url.path + "/Agents", launchctl: { _ throws(DaemonJobError) in }, loginJobs: folder.url.path + "/LaunchAgents")
    }

    /// A copy's folder with an empty program in its bundle.
    private func copy(in folder: TemporaryFolder) throws -> DaemonPlace {
        let place = DaemonPlace(build: .tests, agent: Self.build, agents: folder.url.path + "/Agents")

        try FileManager.default.createDirectory(atPath: (place.executable as NSString).deletingLastPathComponent, withIntermediateDirectories: true)
        _ = FileManager.default.createFile(atPath: place.executable, contents: Data())

        return place
    }

    @Test func linkPointedAtACopyLeadsToIt() throws {
        let folder = try TemporaryFolder()
        let jobs = jobs(in: folder)
        let place = try copy(in: folder)

        #expect(jobs.linkedCopy() == nil)

        try jobs.link(to: place)

        #expect(jobs.link == folder.url.path + "/bin/hangar-session")
        #expect(StableLink.target(of: jobs.link) == place.executable)
        #expect(jobs.linkedCopy() == Self.build)
    }

    @Test func linkToACopyThatIsGoneOrToNoCopyLeadsToNone() throws {
        let folder = try TemporaryFolder()
        let jobs = jobs(in: folder)
        let place = try copy(in: folder)

        try jobs.link(to: place)
        try FileManager.default.removeItem(atPath: place.folder)

        #expect(jobs.linkedCopy() == nil)

        try StableLink.point(jobs.link, at: "/bin/ls")

        #expect(jobs.linkedCopy() == nil)
    }
}
