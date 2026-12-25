//
//  LoginJobTests.swift
//  ZuttoTests
//

import Foundation
import Testing
@testable import ZuttoAgent
@testable import ZuttoAgentTestSupport
@testable import ZuttoRelay
@testable import ZuttoRelayTestSupport

/// The launch agent that starts the copy that keeps the catalog at login, in a folder
/// of the test's in place of `~/Library/LaunchAgents`: the copy's own file, one for
/// the build, pointed at each copy that takes the catalog.
@MainActor
struct LoginJobTests {
    private static let prefix = SessionBuild.debug.agentLabelPrefix

    /// A copy's folder with its launch agent's file, as the app makes it, and its
    /// login job in `LaunchAgents` beside it.
    private static func copy(_ build: String, in folder: TemporaryFolder) throws -> LoginJob {
        let copy = folder.url.appending(path: "Agents/" + build)
        let bundle = copy.appending(path: "Zutto Agent.app").path

        try FileManager.default.createDirectory(atPath: bundle, withIntermediateDirectories: true)

        let job = LoginJob.ofCopy(bundle: bundle, build: ProgramBuild(text: build), of: .debug, in: folder.url.path + "/LaunchAgents")

        try Data("<plist>\(build)</plist>".utf8).write(to: URL(fileURLWithPath: job.copyJob))

        return job
    }

    @Test func theCopysOwnFileStartsAtLogin() throws {
        let folder = try TemporaryFolder()
        let job = try Self.copy("aaaa", in: folder)

        try job.point()

        #expect(job.copyJob == folder.url.path + "/Agents/aaaa/\(Self.prefix)aaaa.plist")
        #expect(job.files == [folder.url.path + "/LaunchAgents/\(Self.prefix)aaaa.plist"])
        #expect(FileManager.default.contents(atPath: job.file) == FileManager.default.contents(atPath: job.copyJob))
    }

    /// Whoever is not the copy itself puts its file there and takes no other away, as
    /// the app does for a keeper whose file is missing: another copy may be taking
    /// the catalog over at that moment. A file that is there with the same in it is
    /// not written again, and a copy without its file puts none.
    @Test func aFileThatIsPutThereTakesNoOtherAway() throws {
        let folder = try TemporaryFolder()
        let older = try Self.copy("aaaa", in: folder)
        let newer = try Self.copy("bbbb", in: folder)

        #expect(!older.isThere)

        try newer.point()
        try older.put()

        #expect(older.isThere)
        #expect(older.files == [older.file, newer.file])
        #expect(FileManager.default.contents(atPath: older.file) == FileManager.default.contents(atPath: older.copyJob))

        let written = try FileManager.default.attributesOfItem(atPath: older.file)[.modificationDate] as? Date

        try older.put()

        #expect(try FileManager.default.attributesOfItem(atPath: older.file)[.modificationDate] as? Date == written)

        try FileManager.default.removeItem(atPath: newer.copyJob)

        #expect(throws: LoginJob.Failure.missingCopyJob(newer.copyJob)) {
            try newer.put()
        }
    }

    /// The copy that takes the catalog over has its file start at login in place of
    /// the one before: never two of a build. Another build's, and anything else in
    /// the folder, are left.
    @Test func aNewerCopyTakesThePlaceOfTheOneBefore() throws {
        let folder = try TemporaryFolder()
        let older = try Self.copy("aaaa", in: folder)
        let newer = try Self.copy("bbbb", in: folder)
        let release = older.folder + "/" + SessionBuild.release.agentLabelPrefix + "cccc.plist"
        let other = older.folder + "/com.example.other.plist"

        try older.point()
        try Data().write(to: URL(fileURLWithPath: release))
        try Data().write(to: URL(fileURLWithPath: other))
        try newer.point()

        #expect(newer.files == [newer.file])
        #expect(FileManager.default.fileExists(atPath: release))
        #expect(FileManager.default.fileExists(atPath: other))

        // Pointed again, as at the next start: nothing changes.
        let written = try FileManager.default.attributesOfItem(atPath: newer.file)[.modificationDate] as? Date

        try newer.point()

        #expect(try FileManager.default.attributesOfItem(atPath: newer.file)[.modificationDate] as? Date == written)
        #expect(newer.files == [newer.file])
    }

    /// A copy without its launch agent's file is not made to start at login, and the
    /// one that did stays.
    @Test func aCopyWithoutItsFileLeavesTheLoginJobAsItIs() throws {
        let folder = try TemporaryFolder()
        let older = try Self.copy("aaaa", in: folder)
        let newer = try Self.copy("bbbb", in: folder)

        try older.point()
        try FileManager.default.removeItem(atPath: newer.copyJob)

        #expect(throws: LoginJob.Failure.missingCopyJob(newer.copyJob)) {
            try newer.point()
        }
        #expect(newer.files == [older.file])
    }

    /// The daemon points the login job at its copy only once it serves the catalog:
    /// not when another agent keeps it.
    @Test func onlyTheDaemonThatServesTheCatalogPointsTheLoginJob() async throws {
        let folder = try TemporaryFolder.short()
        let place = CatalogPlace(folder: folder.url.path + "/c")
        let daemon = folder.url.path + "/d"
        let job = try Self.copy("aaaa", in: folder)

        let keeper = try FakeKeeper(place: place, socket: AgentSocket.path(besideDaemon: daemon), order: AgentOrder(number: 9, installed: 1), retire: .neverAnswered)
        let held = await SessionDaemon.startCatalog(place, besideDaemon: daemon, program: .agentUnderTest, build: nil, order: AgentOrder(number: 1, installed: 1), links: CopyLinks(link: nil, loginJob: job), kinship: Holders.kinshipUnderTest, holderShell: "/bin/cat", log: .none)

        keeper.close()

        guard case .exits = held else {
            Issue.record("the catalog was served while another agent kept it")

            return
        }

        #expect(job.files.isEmpty)

        let served = await SessionDaemon.startCatalog(place, besideDaemon: daemon, program: .agentUnderTest, build: nil, order: AgentOrder(number: 1, installed: 1), links: CopyLinks(link: nil, loginJob: job), kinship: Holders.kinshipUnderTest, holderShell: "/bin/cat", log: .none)

        guard case .served(let catalog) = served else {
            Issue.record("the catalog was not served")

            return
        }

        #expect(job.files == [job.file])

        catalog.close()
    }
}
