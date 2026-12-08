//
//  LinkRun.swift
//  HangarTests
//

import Foundation
import Testing
@testable import Hangar
@testable import HangarRelay
@testable import HangarRelayTestSupport

/// Hangar Agent's program started through a stable link a test made, as `ssh` starts
/// it on another Mac, with pipes on its standard input and output: what it prints is
/// kept, and its lines can be read.
@MainActor
final class LinkRun {
    /// The `hello` a client says on the agent's socket, pinned for good.
    static let hello = Array(#"{"ask":"hello","min_version":1,"version":1}"#.utf8) + [0x0A]

    let child: SessionChild
    let transport: DescriptorTransport

    /// What came out, so far.
    private(set) var output: [UInt8] = []

    /// Whether the output ended.
    private(set) var hasEnded = false

    /// A link in a folder of the test's to a program.
    static func link(in folder: TemporaryFolder, to program: String) throws -> String {
        let link = folder.url.path + "/bin/" + DaemonProgram.linkName

        try StableLink.point(link, at: program)

        return link
    }

    /// - Parameter reads: Whether its output is read here, into `lines`: not when
    ///   the test hands the transport to a client, which reads it.
    init(_ link: String, _ arguments: [String], reads: Bool = true) throws {
        let launcher = SessionBridgeLauncher(executable: URL(fileURLWithPath: link), ordinaryStatuses: [EXIT_SUCCESS, AgentBridge.endedByTheAgent])

        child = try launcher.start(arguments)
        transport = launcher.transport(to: child)

        guard reads else {
            return
        }

        Task { [transport] in
            for await bytes in transport.received {
                self.output += bytes
            }

            self.hasEnded = true
        }
    }

    /// The whole lines that came out.
    var lines: [[UInt8]] {
        output.split(separator: 0x0A, omittingEmptySubsequences: true).dropLast(output.last == 0x0A ? 0 : 1).map(Array.init)
    }

    /// Waits for a number of lines.
    func waitForLines(_ count: Int) async {
        await waitUntil(timeout: .seconds(60)) { self.lines.count >= count || self.hasEnded }
    }

    /// How the program ended, waited for.
    func ended() async -> SessionChildEnd {
        await child.ended.value
    }
}
