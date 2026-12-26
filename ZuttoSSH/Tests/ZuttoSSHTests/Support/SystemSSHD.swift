//
//  SystemSSHD.swift
//  Zutto
//

#if os(macOS)
import Foundation
import Synchronization
import ZuttoSSH

/// The Mac's own `/usr/sbin/sshd`, started by a test as the current user on a free
/// port of 127.0.0.1, with a configuration, a host key and an `authorized_keys` of the
/// test's own in a temporary folder. It reads nothing of the system's `sshd` or of
/// `~/.ssh` (`PermitUserRC no`), and writes nothing there. A program it runs is still
/// started by the account's own shell, as any program run over SSH is.
///
/// It runs under a small script that holds a pipe from the test: when the test lets go
/// of it, also by crashing, the script ends `sshd` and every process it started.
final class SystemSSHD {
    /// The script: `sshd` in the foreground of nothing, its log in a file, until the
    /// pipe on standard input closes or the script is told to end (SIGTERM, which
    /// `stop()` sends one that did not end in time); then it and all that descends
    /// from it are ended and the folder is removed. The script itself ignores the
    /// signals that end a test run from the keyboard, so that it still does so when
    /// the test was interrupted, as its pipe closes then.
    private static let script = """
        #!/bin/sh
        trap '' HUP INT
        ( trap - HUP INT; exec /usr/sbin/sshd -D -e -f "$1" 2>> "$2" ) &
        sshd=$!
        reader=
        folder=$4
        echo $sshd > "$3"

        # Every process below one. The function calls itself, so what it loops
        # over is its own.
        descendants() {
            local child

            for child in $(pgrep -P "$1"); do
                descendants "$child"
                echo "$child"
            done
        }

        end() {
            started=$(descendants $sshd)
            kill $sshd $started $reader 2> /dev/null
            sleep 0.2
            kill -9 $sshd $started 2> /dev/null
            wait $sshd 2> /dev/null
            rm -rf "$folder"
        }

        trap 'end; exit 0' TERM

        # The end of the input is waited for beside the script, so that being told
        # to end is heard meanwhile.
        cat <&0 > /dev/null &
        reader=$!
        wait $reader

        end
        exit 0

        """

    let port: Int
    let hostKey: SSHHostKey

    private let folder: URL
    private let runner = Process()
    private let hold = Pipe()
    private let ended = DispatchSemaphore(value: 0)
    private let isStopped = Mutex(false)

    /// - Parameters:
    ///   - options: Lines of `sshd_config` for this server, before the ones every
    ///     test's server has: the first line that sets an option counts.
    ///   - authorized: The keys that may log in.
    init(options: [String] = [], authorized: [SSHSigner]) throws {
        folder = FileManager.default.temporaryDirectory.appending(path: "zutto-sshd-\(UUID().uuidString.prefix(8))")
        port = try Self.freePort()

        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: false, attributes: [.posixPermissions: 0o700])

        try Self.run("/usr/bin/ssh-keygen", "-q", "-t", "ed25519", "-N", "", "-f", folder.appending(path: "host_ed25519").path)

        let line = try String(contentsOf: folder.appending(path: "host_ed25519.pub"), encoding: .utf8)

        guard let hostKey = SSHHostKey(line: line.trimmingCharacters(in: .whitespacesAndNewlines)) else {
            throw Failure(what: "the host key ssh-keygen made cannot be read: \(line)")
        }

        self.hostKey = hostKey

        let keys = authorized.map { $0.publicKey + " a test's key\n" }.joined()

        try keys.write(to: folder.appending(path: "authorized_keys"), atomically: true, encoding: .utf8)
        try FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: folder.appending(path: "authorized_keys").path)

        let configuration = options + [
            "Port \(port)",
            "ListenAddress 127.0.0.1",
            "HostKey \(folder.appending(path: "host_ed25519").path)",
            "PidFile none",
            "AuthorizedKeysFile \(folder.appending(path: "authorized_keys").path)",
            "PubkeyAuthentication yes",
            "PasswordAuthentication no",
            "KbdInteractiveAuthentication no",
            "UsePAM no",
            "StrictModes no",
            "PermitUserRC no",
            "PerSourcePenalties no",
            "MaxStartups 100",
            "LogLevel DEBUG1",
        ]

        try (configuration.joined(separator: "\n") + "\n").write(to: folder.appending(path: "sshd_config"), atomically: true, encoding: .utf8)
        try Self.script.write(to: folder.appending(path: "run.sh"), atomically: true, encoding: .utf8)

        runner.executableURL = URL(filePath: "/bin/sh")
        runner.arguments = [
            folder.appending(path: "run.sh").path,
            folder.appending(path: "sshd_config").path,
            folder.appending(path: "sshd.log").path,
            folder.appending(path: "sshd.pid").path,
            folder.path,
        ]
        runner.standardInput = hold
        runner.standardOutput = FileHandle.nullDevice
        runner.standardError = FileHandle.nullDevice
        runner.terminationHandler = { [ended] _ in
            ended.signal()
        }

        try runner.run()

        guard waitUntilItListens() else {
            let said = log

            stop()

            throw Failure(what: "sshd did not listen on port \(port): \(said)")
        }
    }

    deinit {
        stop()
    }

    /// Ends `sshd` and everything it started, and removes its folder. The script's end
    /// is heard through the process's own handler: `waitUntilExit` waits on the run
    /// loop of whichever thread calls it, which a test's thread does not always turn.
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

        try? FileManager.default.removeItem(at: folder)
    }

    /// What `sshd` and the processes of its connections logged so far.
    var log: String {
        (try? String(contentsOf: folder.appending(path: "sshd.log"), encoding: .utf8)) ?? ""
    }

    /// How often the keys of a connection were exchanged again, as the log says it.
    var renewals: Int {
        max(log.components(separatedBy: "SSH2_MSG_NEWKEYS sent").count - 2, 0)
    }

    /// A file in the server's folder, for a program a test runs to write to.
    func file(_ name: String) -> URL {
        folder.appending(path: name)
    }

    /// The server as a test connects to it, with the host key it has, another, or
    /// none.
    func server(hostKey: SSHHostKey?) -> SSHServer {
        SSHServer(host: "127.0.0.1", port: port, user: NSUserName(), hostKey: hostKey)
    }

    /// The processes that serve the connections there are now: `sshd`'s children.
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

    /// Sends a signal to the process that takes the connections.
    func signalListener(_ signal: Int32) {
        guard let listener = (try? String(contentsOf: folder.appending(path: "sshd.pid"), encoding: .utf8)).flatMap({ pid_t($0.trimmingCharacters(in: .whitespacesAndNewlines)) }) else {
            return
        }

        kill(listener, signal)
    }

    /// What this Mac's system still has of the connections that were made to the
    /// server, on the side of whoever connected, as `netstat` lists them: each with
    /// its own port and its state. One that was closed in order while the server
    /// does not answer is still there; one that was reset is not.
    ///
    /// - Throws: When `netstat` did not run, or listed nothing a connection could be
    ///   read from: no list is not an empty one.
    func leftOfConnections() throws -> [String] {
        try leftOfConnections(in: Self.output(of: Self.netstat[0], Self.netstat[1], Self.netstat[2]))
    }

    /// The program that lists the system's connections, with its arguments.
    static let netstat = ["/usr/sbin/netstat", "-anp", "tcp"]

    /// Whether the system lists its TCP connections to a program like this one. macOS
    /// 27.3 does not: `netstat` started from here ends well and says nothing, though it
    /// lists them all from a shell. Nothing else lists a connection that no process has
    /// any more, so a test that asks for those is left out there. Asked once, with a
    /// socket of its own that listens.
    static let listsConnections: Bool = {
        guard let (descriptor, port) = try? boundSocket() else {
            return false
        }

        defer { close(descriptor) }

        guard listen(descriptor, 1) == 0, let listed = try? output(of: netstat[0], netstat[1], netstat[2]) else {
            return false
        }

        return listed.contains("127.0.0.1.\(port) ")
    }()

    /// The same, read from what `netstat` listed at some moment.
    func leftOfConnections(in listed: String) throws -> [String] {
        // The listening server itself is in every list that can be trusted.
        guard listed.contains("127.0.0.1.\(port) ") || listed.contains("127.0.0.1.\(port)\t") else {
            throw Failure(what: "netstat does not list the server on port \(port): \(listed.prefix(200))")
        }

        return listed.split(whereSeparator: \.isNewline).compactMap { line in
            let columns = line.split(separator: " ")

            guard columns.count >= 6, columns[4] == "127.0.0.1.\(port)" else {
                return nil
            }

            return "\(columns[3]) \(columns[5])"
        }
    }

    private func waitUntilItListens() -> Bool {
        for _ in 0..<500 {
            if log.contains("Server listening on 127.0.0.1 port \(port)") {
                return true
            }

            if !runner.isRunning {
                return false
            }

            usleep(10000)
        }

        return false
    }

    private static func descendants(of process: pid_t) -> [pid_t] {
        let children = ((try? output(of: "/usr/bin/pgrep", "-P", "\(process)")) ?? "")
            .split(whereSeparator: \.isNewline)
            .compactMap { pid_t($0) }

        return children.flatMap { descendants(of: $0) + [$0] }
    }

    /// A port of 127.0.0.1 nobody listens on now: the system chooses it for a socket
    /// that is closed again at once.
    private static func freePort() throws -> Int {
        let (descriptor, port) = try boundSocket()

        close(descriptor)

        return port
    }

    /// A socket on a port of 127.0.0.1 that the system chose, for the caller to close.
    private static func boundSocket() throws -> (descriptor: Int32, port: Int) {
        let descriptor = socket(AF_INET, SOCK_STREAM, 0)

        guard descriptor >= 0 else {
            throw Failure(what: "no socket: \(String(cString: strerror(errno)))")
        }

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
            let reason = String(cString: strerror(errno))

            close(descriptor)

            throw Failure(what: "no free port: \(reason)")
        }

        return (descriptor, Int(UInt16(bigEndian: address.sin_port)))
    }

    private static func run(_ program: String, _ arguments: String...) throws {
        let process = Process()

        process.executableURL = URL(filePath: program)
        process.arguments = arguments
        process.standardInput = FileHandle.nullDevice

        try runToItsEnd(process)

        guard process.terminationStatus == 0 else {
            throw Failure(what: "\(program) ended with \(process.terminationStatus)")
        }
    }

    private static func output(of program: String, _ arguments: String...) throws -> String {
        let process = Process()
        let pipe = Pipe()

        process.executableURL = URL(filePath: program)
        process.arguments = arguments
        process.standardInput = FileHandle.nullDevice
        process.standardOutput = pipe
        process.standardError = FileHandle.nullDevice

        let ended = DispatchSemaphore(value: 0)

        process.terminationHandler = { _ in
            ended.signal()
        }

        try process.run()

        let data = pipe.fileHandleForReading.readDataToEndOfFile()

        ended.wait()

        return String(decoding: data, as: UTF8.self)
    }

    private static func runToItsEnd(_ process: Process) throws {
        let ended = DispatchSemaphore(value: 0)

        process.terminationHandler = { _ in
            ended.signal()
        }

        try process.run()
        ended.wait()
    }

    struct Failure: Error, CustomStringConvertible {
        let what: String

        var description: String {
            what
        }
    }
}
#endif
