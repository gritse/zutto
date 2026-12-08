//
//  LoginJobTests.swift
//  HangarTests
//

import Foundation
import Testing
@testable import Hangar
@testable import HangarRelay
@testable import HangarRelayTestSupport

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
        let bundle = copy.appending(path: "Hangar Agent.app").path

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
}
