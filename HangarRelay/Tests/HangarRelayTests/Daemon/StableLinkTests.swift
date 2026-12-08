//
//  StableLinkTests.swift
//  HangarRelayTests
//

import Foundation
import Testing
@testable import HangarRelay
@testable import HangarRelayTestSupport

/// The stable link beside the copies: made and pointed elsewhere under a name of its
/// own and renamed, so that it always leads somewhere and nothing is left beside it;
/// and the program's build found through it, as the system does not follow it for
/// `Bundle.main`.
struct StableLinkTests {
    /// A copy's bundle, with the program and the identifier of a debug build's agent.
    private static func copy(in folder: TemporaryFolder, named name: String) throws -> String {
        let bundle = folder.url.appending(path: "Agents/\(name)/Hangar Agent.app")
        let macOS = bundle.appending(path: "Contents/MacOS")
        let info: [String: Any] = ["CFBundleIdentifier": "com.secfolder.Hangar.debug.agent", "CFBundleExecutable": "Hangar Agent"]

        try FileManager.default.createDirectory(at: macOS, withIntermediateDirectories: true)
        try PropertyListSerialization.data(fromPropertyList: info, format: .xml, options: 0)
            .write(to: bundle.appending(path: "Contents/Info.plist"))
        _ = FileManager.default.createFile(atPath: macOS.appending(path: "Hangar Agent").path, contents: Data())

        return DaemonProgram.executable(inBundle: bundle.path)
    }

    @Test func linkIsBesideTheCopiesInTheBuildsFolder() {
        let support = URL(fileURLWithPath: "/Users/me/Library/Application Support")

        #expect(StableLink.path(of: .debug, in: support) == "/Users/me/Library/Application Support/Hangar.debug/bin/hangar-session")
        #expect(StableLink.path(of: .release, in: support) == "/Users/me/Library/Application Support/Hangar/bin/hangar-session")
        #expect(StableLink.path(besideAgents: "/Users/me/Library/Application Support/Hangar/Agents") == StableLink.path(of: .release, in: support))
    }

    /// Made with its folder, then pointed at another copy: it leads to the program
    /// each time, and no link under another name is left in its folder.
    @Test func pointingMakesTheLinkThenReplacesIt() throws {
        let folder = try TemporaryFolder()
        let first = try Self.copy(in: folder, named: "1")
        let second = try Self.copy(in: folder, named: "2")
        let link = StableLink.path(besideAgents: folder.url.appending(path: "Agents").path)

        try StableLink.point(link, at: first)

        #expect(StableLink.target(of: link) == first)
        #expect(FileManager.default.fileExists(atPath: link))

        try StableLink.point(link, at: second)

        #expect(StableLink.target(of: link) == second)
        #expect(try FileManager.default.contentsOfDirectory(atPath: (link as NSString).deletingLastPathComponent) == [DaemonProgram.linkName])
    }

    /// A link being made that one cut short left behind is removed when the link is
    /// next made; one made a moment ago is left to its maker.
    @Test func linksLeftBehindAreSweptAway() throws {
        let folder = try TemporaryFolder()
        let program = try Self.copy(in: folder, named: "1")
        let link = folder.url.appending(path: "bin/hangar-session").path
        let bin = folder.url.appending(path: "bin").path
        let old = bin + "/" + StableLink.madePrefix + "old"
        let young = bin + "/" + StableLink.madePrefix + "young"

        try FileManager.default.createDirectory(atPath: bin, withIntermediateDirectories: true)
        #expect(symlink(program, old) == 0)
        #expect(symlink(program, young) == 0)

        var times = [timeval(tv_sec: 1000, tv_usec: 0), timeval(tv_sec: 1000, tv_usec: 0)]

        #expect(lutimes(old, &times) == 0)

        try StableLink.point(link, at: program)

        #expect(try FileManager.default.contentsOfDirectory(atPath: bin).sorted() == [StableLink.madePrefix + "young", DaemonProgram.linkName].sorted())
    }

    @Test func noLinkLeadsNowhere() throws {
        let folder = try TemporaryFolder()

        #expect(StableLink.target(of: folder.url.appending(path: "bin/hangar-session").path) == nil)
    }

    /// Through the link, the program's bundle and build are its copy's.
    @Test func programThroughTheLinkIsItsCopys() throws {
        let folder = try TemporaryFolder()
        let program = try Self.copy(in: folder, named: "1")
        let link = folder.url.appending(path: "bin/hangar-session").path
        let notAProgram = (program as NSString).deletingLastPathComponent

        try StableLink.point(link, at: program)

        #expect(StableLink.bundle(ofProgram: link)?.hasSuffix("/Agents/1/Hangar Agent.app") == true)
        #expect(StableLink.build(ofProgram: link) == .debug)
        #expect(StableLink.build(ofProgram: notAProgram) == nil)
        #expect(StableLink.build(ofProgram: nil) == nil)
    }
}
