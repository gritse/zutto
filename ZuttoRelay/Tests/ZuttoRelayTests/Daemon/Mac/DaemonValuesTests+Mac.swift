//
//  DaemonValuesTests+Mac.swift
//  ZuttoTests
//

import Foundation
import Testing
@testable import ZuttoRelay
@testable import ZuttoRelayTestSupport

// What is the Mac's of the daemon's values: a build's socket in the user's temporary
// folder, and a bundle's build, read from its signature.

extension DaemonValuesTests {
    @Test func daemonOfAnAgentsBuildListensInZuttosBuildsFolderUnderItsBuild() {
        let base = "/var/folders/ab/cdef/T/"
        let agent = ProgramBuild(text: "bc945e6c102b83b836e3e92d5a008b9c773810b5")

        #expect(DaemonSocket.path(of: .release, agent: agent, in: base) == "/var/folders/ab/cdef/T/zutto/daemon-bc945e6c102b83b8")
        #expect(DaemonSocket.path(of: .debug, agent: agent, in: base) == "/var/folders/ab/cdef/T/zutto-debug/daemon-bc945e6c102b83b8")
    }

    /// The longest: a debug build's folder, and a build of a hash of 32 bytes.
    @Test func socketOfAnyDaemonFitsAnAddress() {
        let longest = ProgramBuild(text: String(repeating: "f", count: 64))

        #expect(DaemonSocket.path(of: .debug, agent: longest).utf8.count <= SessionSocket.maxPathLength)
    }

    @Test func buildOfWhatHasNoSignatureIsNotRead() throws {
        let folder = try TemporaryFolder()

        #expect(ProgramBuild(bundle: folder.url.appending(path: "Nothing.app").path) == nil)
        #expect(ProgramBuild(bundle: folder.url.path) == nil)
    }

    /// A program of the system's, which every Mac has, signed.
    @Test func buildOfASignedProgramIsItsSignaturesHash() throws {
        let build = try #require(ProgramBuild(bundle: "/bin/ls"))

        #expect(ProgramBuild.isBuild(build.text))
        #expect(ProgramBuild(bundle: "/bin/ls") == build)
        #expect(ProgramBuild(bundle: "/bin/cat") != build)
    }
}
