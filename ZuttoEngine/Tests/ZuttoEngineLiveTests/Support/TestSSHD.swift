//
//  TestSSHD.swift
//  ZuttoEngineLiveTests
//

#if os(macOS)
import Foundation
import Synchronization

/// An `sshd` of the test's own on a free port of 127.0.0.1, started by
/// `Tools/test-sshd.sh`: the Mac's `/usr/sbin/sshd` as the current user, with files of
/// its own in a temporary folder, and nothing of the system's `sshd` or of `~/.ssh`.
///
/// The script holds a pipe from the test: when the test lets go of it, also by
/// crashing, the script ends `sshd` and every process it started, and removes the
/// folder, with what a test keeps in it (`kept`).
nonisolated final class TestSSHD: Sendable {
    let port: Int

    /// The host key's fingerprint, as `ssh-keygen -l` prints it.
    let fingerprint: String

    private let folder: URL
    private let runner = Process()
    private let hold = Pipe()
    private let ended = DispatchSemaphore(value: 0)
    private let isStopped = Mutex(false)

    /// - Parameter options: Lines of `sshd_config` for this server, before the ones
    ///   every test's server has: the first line that sets an option counts.
    init(options: [String] = []) throws {
        folder = FileManager.default.temporaryDirectory.appending(path: "zutto-engine-sshd-\(UUID().uuidString.prefix(8))")
        port = try Self.freePort()

        let said = Pipe()
        let script = URL(filePath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .appending(path: "Tools/test-sshd.sh")

        runner.executableURL = URL(filePath: "/bin/sh")
        runner.arguments = [script.path, folder.path, "\(port)"] + options
        runner.standardInput = hold
        runner.standardOutput = said
        runner.standardError = FileHandle.nullDevice
        runner.terminationHandler = { [ended] _ in
            ended.signal()
        }

        try runner.run()

        // The script says one line when `sshd` listens, and ends without one otherwise.
        let line = String(decoding: said.fileHandleForReading.availableData, as: UTF8.self)
        let words = line.split(whereSeparator: \.isWhitespace)

        guard words.count == 3, words[0] == "listening", words[1] == "\(port)" else {
            try? hold.fileHandleForWriting.close()

            throw Failure(what: "sshd did not listen on port \(port): \(line)")
        }

        fingerprint = String(words[2])
    }

    deinit {
        stop()
    }

    /// A folder for what a test keeps, inside the server's own, so that it goes with
    /// it also when the test does not end as it should.
    var kept: URL {
        folder.appending(path: "kept", directoryHint: .isDirectory)
    }

    /// The home folder of whoever logs in: the server's own, and empty, so that the
    /// machine has no Zutto and nothing of the person's until a test puts it there.
    var home: URL {
        folder.appending(path: "home", directoryHint: .isDirectory)
    }

    /// Where a Linux machine's agent is looked for, in the home folder.
    private var agent: URL {
        home.appending(path: ".local/bin/zutto-session")
    }

    /// Installs Zutto's agent on the machine, as a person does on a Linux machine: a
    /// link to the program in `~/.local/bin`.
    func install(agent program: URL) throws {
        try uninstallAgent()
        try FileManager.default.createDirectory(at: agent.deletingLastPathComponent(), withIntermediateDirectories: true)
        try FileManager.default.createSymbolicLink(at: agent, withDestinationURL: program)
    }

    /// Installs a script in the agent's place, which the machine's shell runs.
    func install(agentScript script: String) throws {
        try uninstallAgent()
        try FileManager.default.createDirectory(at: agent.deletingLastPathComponent(), withIntermediateDirectories: true)
        try script.write(to: agent, atomically: false, encoding: .utf8)
        try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: agent.path)
    }

    /// Takes the agent away again.
    func uninstallAgent() throws {
        if (try? agent.checkResourceIsReachable()) == true || (try? FileManager.default.destinationOfSymbolicLink(atPath: agent.path)) != nil {
            try FileManager.default.removeItem(at: agent)
        }
    }

    /// The user a test logs in as: the one `sshd` runs as.
    var user: String {
        NSUserName()
    }

    /// Lets these keys log in, and no others: the lines of `authorized_keys`.
    func authorize(_ lines: [String]) throws {
        try lines.map { $0 + "\n" }.joined().write(to: folder.appending(path: "authorized_keys"), atomically: false, encoding: .utf8)
    }

    /// What `sshd` and the processes of its connections logged so far.
    var log: String {
        (try? String(contentsOf: folder.appending(path: "sshd.log"), encoding: .utf8)) ?? ""
    }

    /// How many logins it took so far, as its log says.
    var logins: Int {
        log.components(separatedBy: "Accepted publickey for ").count - 1
    }

    /// A file in the server's folder, for a program a test runs there to write to.
    func file(_ name: String) -> URL {
        folder.appending(path: name)
    }

    /// The processes there are now below the one that listens: those that serve its
    /// connections, and what was started on them.
    var connections: [pid_t] {
        guard let listener = (try? String(contentsOf: folder.appending(path: "sshd.pid"), encoding: .utf8)).flatMap({ pid_t($0.trimmingCharacters(in: .whitespacesAndNewlines)) }) else {
            return []
        }

        return Self.descendants(of: listener)
    }

    /// Sends a signal to every process of every connection.
    func signalConnections(_ signal: Int32) {
        for process in connections {
            kill(process, signal)
        }
    }

    private static func descendants(of process: pid_t) -> [pid_t] {
        let children = output(of: "/usr/bin/pgrep", "-P", "\(process)")
            .split(whereSeparator: \.isNewline)
            .compactMap { pid_t($0) }

        return children.flatMap { descendants(of: $0) + [$0] }
    }

    /// What a program prints, or nothing when it could not be run.
    private static func output(of program: String, _ arguments: String...) -> String {
        let process = Process()
        let pipe = Pipe()
        let ended = DispatchSemaphore(value: 0)

        process.executableURL = URL(filePath: program)
        process.arguments = arguments
        process.standardInput = FileHandle.nullDevice
        process.standardOutput = pipe
        process.standardError = FileHandle.nullDevice
        process.terminationHandler = { _ in
            ended.signal()
        }

        guard (try? process.run()) != nil else {
            return ""
        }

        let data = pipe.fileHandleForReading.readDataToEndOfFile()

        ended.wait()

        return String(decoding: data, as: UTF8.self)
    }

    /// Ends `sshd` and everything it started, and removes its folder.
    func stop() {
        guard !isStopped.withLock({ stopped in
            defer { stopped = true }

            return stopped
        }) else {
            return
        }

        try? hold.fileHandleForWriting.close()

        if ended.wait(timeout: .now() + 10) == .timedOut {
            runner.terminate()
        }
    }

    /// A port of 127.0.0.1 nobody listens on now: the system chooses it for a socket
    /// that is closed again at once.
    static func freePort() throws -> Int {
        let descriptor = socket(AF_INET, SOCK_STREAM, 0)

        guard descriptor >= 0 else {
            throw Failure(what: "no socket: \(String(cString: strerror(errno)))")
        }

        defer { close(descriptor) }

        var address = sockaddr_in()

        address.sin_len = UInt8(MemoryLayout<sockaddr_in>.size)
        address.sin_family = sa_family_t(AF_INET)
        address.sin_addr.s_addr = inet_addr("127.0.0.1")

        var length = socklen_t(MemoryLayout<sockaddr_in>.size)

        let isBound = withUnsafeMutablePointer(to: &address) { pointer in
            pointer.withMemoryRebound(to: sockaddr.self, capacity: 1) { address in
                bind(descriptor, address, length) == 0 && getsockname(descriptor, address, &length) == 0
            }
        }

        guard isBound else {
            throw Failure(what: "no free port: \(String(cString: strerror(errno)))")
        }

        return Int(UInt16(bigEndian: address.sin_port))
    }

    struct Failure: Error, CustomStringConvertible {
        let what: String

        var description: String {
            what
        }
    }
}
#endif
