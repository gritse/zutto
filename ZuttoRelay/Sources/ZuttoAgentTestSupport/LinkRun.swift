//
//  LinkRun.swift
//  ZuttoTests
//

import Foundation
import Testing
@testable import ZuttoAgent
@testable import ZuttoRelay
@testable import ZuttoRelayTestSupport

/// Zutto Agent's program started through a stable link a test made, as `ssh` starts
/// it on another Mac, with pipes on its standard input and output: what it prints is
/// kept, and its lines can be read. It is started with Foundation's `Process`, as the
/// app starts a program that carries the protocol.
@MainActor
final class LinkRun {
    /// How the program ended.
    enum End: Equatable, Sendable {
        /// It exited, with this status.
        case exited(Int32)

        /// A signal of this number ended it.
        case signalled(Int32)
    }

    /// The program that runs: how it ended, and what it said on its standard error,
    /// each once it ended.
    struct Child: Sendable {
        let pid: pid_t
        let ended: Task<End, Never>
        let complaints: Task<String, Never>
    }

    /// The `hello` a client says on the agent's socket, pinned for good.
    static let hello = Array(#"{"ask":"hello","min_version":1,"version":1}"#.utf8) + [0x0A]

    let child: Child
    let transport: DescriptorTransport

    /// What came out, so far.
    private(set) var output: [UInt8] = []

    /// Whether the output ended.
    private(set) var hasEnded = false

    /// A link in a folder of the test's to a program, as the stable link is to the
    /// agent's.
    static func link(in folder: TemporaryFolder, to program: String) throws -> String {
        let bin = folder.url.path + "/bin"
        let link = bin + "/" + DaemonProgram.linkName

        try FileManager.default.createDirectory(atPath: bin, withIntermediateDirectories: true)
        try FileManager.default.createSymbolicLink(atPath: link, withDestinationPath: program)

        return link
    }

    /// - Parameters:
    ///   - reads: Whether its output is read here, into `lines`: not when the test
    ///     hands the transport to a client, which reads it.
    ///   - environment: Variables it is started with, beside the usual few.
    init(_ link: String, _ arguments: [String], reads: Bool = true, environment: [String: String] = [:]) throws {
        let toChild = DescriptorPipes.pipe()
        let fromChild = DescriptorPipes.pipe()
        let errors = Pipe()
        let program = Process()
        let (exits, exited) = AsyncStream.makeStream(of: Void.self)

        program.executableURL = URL(fileURLWithPath: link)
        program.arguments = arguments
        program.environment = ToolRun.usualEnvironment
            .merging(["HOME": NSHomeDirectory()]) { _, home in home }
            .merging(environment) { _, named in named }
        program.standardInput = FileHandle(fileDescriptor: toChild.reading, closeOnDealloc: false)
        program.standardOutput = FileHandle(fileDescriptor: fromChild.writing, closeOnDealloc: false)
        program.standardError = errors

        program.terminationHandler = { _ in
            exited.finish()
        }

        do {
            try program.run()
        } catch {
            for descriptor in [toChild.reading, toChild.writing, fromChild.reading, fromChild.writing] {
                close(descriptor)
            }

            throw error
        }

        // From here on the program alone holds its ends, so that its going away is
        // the end of what is read.
        close(toChild.reading)
        close(fromChild.writing)

        let finished = Task {
            for await _ in exits {}

            let said = (try? errors.fileHandleForReading.readToEnd()) ?? Data()
            let end: End = program.terminationReason == .uncaughtSignal
                ? .signalled(program.terminationStatus)
                : .exited(program.terminationStatus)

            return (end: end, said: String(decoding: said, as: UTF8.self))
        }

        child = Child(
            pid: program.processIdentifier,
            ended: Task { await finished.value.end },
            complaints: Task { await finished.value.said }
        )
        transport = DescriptorTransport(reading: fromChild.reading, writing: toChild.writing, log: .none)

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
    func ended() async -> End {
        await child.ended.value
    }

    /// Runs the program through a link with its input on a pipe that has these bytes
    /// and is closed, as `echo … | zutto-session connect` has it, to its end.
    static func piped(_ link: String, _ arguments: [String], input bytes: [UInt8]) async throws -> (status: Int32, output: [UInt8], errors: String) {
        let program = Process()
        let (pipe, output, errors) = (Pipe(), Pipe(), Pipe())
        let (exits, exited) = AsyncStream.makeStream(of: Void.self)

        try pipe.fileHandleForWriting.write(contentsOf: Data(bytes))
        try pipe.fileHandleForWriting.close()

        program.executableURL = URL(fileURLWithPath: link)
        program.arguments = arguments
        program.environment = ToolRun.usualEnvironment
        program.standardInput = pipe
        program.standardOutput = output
        program.standardError = errors

        program.terminationHandler = { _ in
            exited.finish()
        }

        try program.run()

        for await _ in exits {}

        let printed = try output.fileHandleForReading.readToEnd() ?? Data()
        let said = try errors.fileHandleForReading.readToEnd() ?? Data()

        return (program.terminationStatus, Array(printed), String(decoding: said, as: UTF8.self))
    }
}
