//
//  LoopbackCut.swift
//  Zutto
//

#if os(macOS)
import Foundation

/// A network that went without a word, for a test's own server on 127.0.0.1: the
/// Mac's packet filter drops everything the loopback carries to and from one port, so
/// neither side hears of the other, and what was sent stays where it was sent from. A
/// relay in between could not play that, as it would take the bytes itself.
///
/// It needs `pfctl` as root, so it is there only when `ZUTTO_SSH_PF_ANCHOR` names the
/// anchor to write the rules into, which `Tools/test-lost-network.sh` does, on a Mac
/// whose `sudo` asks nothing: the script switches the filter on, and takes the anchor's
/// rules out again when the tests are over, however they ended.
struct LoopbackCut {
    private let anchor: String

    /// The cut, where the tests were started with one.
    static let here = ProcessInfo.processInfo.environment["ZUTTO_SSH_PF_ANCHOR"].map(LoopbackCut.init)

    private init(anchor: String) {
        self.anchor = anchor
    }

    /// Drops everything to and from the port, from now on.
    func drop(port: Int) throws {
        let rules = """
            block drop quick on lo0 proto tcp from any to any port = \(port)
            block drop quick on lo0 proto tcp from any port = \(port) to any

            """

        try pfctl(["-q", "-a", anchor, "-f", "-"], input: rules)
    }

    /// The loopback carries everything again.
    func carryAgain() throws {
        try pfctl(["-q", "-a", anchor, "-F", "rules"], input: "")
    }

    private func pfctl(_ arguments: [String], input: String) throws {
        let process = Process()
        let pipe = Pipe()
        let ended = DispatchSemaphore(value: 0)

        process.executableURL = URL(filePath: "/usr/bin/sudo")
        process.arguments = ["-n", "/sbin/pfctl"] + arguments
        process.standardInput = pipe
        process.standardOutput = FileHandle.nullDevice
        process.standardError = FileHandle.nullDevice

        process.terminationHandler = { _ in
            ended.signal()
        }

        try process.run()
        pipe.fileHandleForWriting.write(Data(input.utf8))
        try pipe.fileHandleForWriting.close()
        ended.wait()

        guard process.terminationStatus == 0 else {
            throw SystemSSHD.Failure(what: "pfctl \(arguments.joined(separator: " ")) ended with \(process.terminationStatus)")
        }
    }
}
#endif
