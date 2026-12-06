//
//  DaemonValuesTests.swift
//  HangarTests
//

import Foundation
import Testing
@testable import HangarKit
@testable import HangarRelay
@testable import HangarRelayTestSupport

/// What the daemon and whoever asks it write to each other, as values: the requests
/// and the replies as their lines, the line itself with its limit, where a build's
/// daemon listens, and what tells one build of the program from another.
struct DaemonValuesTests {
    private func text(_ bytes: [UInt8]) -> String {
        String(decoding: bytes, as: UTF8.self)
    }

    private func stream(_ chunks: [String], ends: Bool = true) -> AsyncStream<[UInt8]> {
        let (stream, continuation) = AsyncStream.makeStream(of: [UInt8].self)

        for chunk in chunks {
            continuation.yield(Array(chunk.utf8))
        }

        if ends {
            continuation.finish()
        }

        return stream
    }

    // MARK: Requests

    @Test func requestsAreOneLineEachWithTheirNamesWrittenOut() {
        #expect(text(DaemonLine.encoded(DaemonRequest.hello)) == "{\"ask\":\"hello\"}\n")
        #expect(text(DaemonLine.encoded(DaemonRequest.restart)) == "{\"ask\":\"restart\"}\n")
        #expect(text(DaemonLine.encoded(DaemonRequest.start(socket: "/t/hangar/s 1"))) == "{\"ask\":\"start\",\"socket\":\"/t/hangar/s 1\"}\n")
    }

    @Test func requestWithFieldsThatAreNotKnownIsRead() {
        let line = Array("{\"ask\":\"start\",\"socket\":\"/t/s\",\"shell\":\"/bin/zsh\",\"later\":{\"a\":1}}".utf8)

        #expect(DaemonLine.decoded(DaemonRequest.self, from: line) == .start(socket: "/t/s"))
    }

    @Test(arguments: ["", "hello", "[]", "{\"socket\":\"/t/s\"}", "{\"ask\":7}"])
    func whatIsNoRequestIsNotReadAsOne(line: String) {
        #expect(DaemonLine.decoded(DaemonRequest.self, from: Array(line.utf8)) == nil)
    }

    // MARK: Replies

    /// A whole answer to `hello`, as a daemon of this version writes it: the names
    /// in it are what every later app reads.
    @Test func helloIsWrittenWithTheNamesAnOlderDaemonUses() {
        let hello = DaemonReply.hello(build: ProgramBuild(text: "1.2.3.4.5"), pid: 412, executable: "/Applications/Hangar.app/Contents/MacOS/Hangar", disclaims: true)
        let line = "{\"build\":\"1.2.3.4.5\",\"daemon\":1,\"disclaims\":true,\"executable\":\"/Applications/Hangar.app/Contents/MacOS/Hangar\",\"pid\":412}"

        #expect(text(DaemonLine.encoded(hello)) == line + "\n")
        #expect(DaemonLine.decoded(DaemonReply.self, from: Array(line.utf8)) == hello)
        #expect(DaemonHello(hello) == DaemonHello(build: "1.2.3.4.5", executable: "/Applications/Hangar.app/Contents/MacOS/Hangar", pid: 412, disclaims: true))
    }

    @Test func emptyReplyIsReadWithNothingInIt() {
        let reply = DaemonLine.decoded(DaemonReply.self, from: Array("{}".utf8))

        #expect(reply == DaemonReply())
        #expect(reply.map(DaemonHello.init) == DaemonHello())
    }

    @Test func replyWithFieldsThatAreNotKnownIsRead() {
        let line = Array("{\"status\":0,\"pid\":4321,\"sessions\":[1,2],\"daemon\":9,\"uptime\":12.5}".utf8)

        #expect(DaemonLine.decoded(DaemonReply.self, from: line) == DaemonReply(daemon: 9, pid: 4321, status: 0))
    }

    @Test func outcomeOfAStartIsAnsweredAsItsStatusWithTheProcessOrWhatWentWrong() {
        #expect(text(DaemonLine.encoded(DaemonReply.started(.started(4321)))) == "{\"pid\":4321,\"status\":0}\n")
        #expect(
            text(DaemonLine.encoded(DaemonReply.started(.failed(SessionExitStatus.noAnswer, "the session did not listen in time"))))
                == "{\"message\":\"the session did not listen in time\",\"status\":75}\n"
        )
        #expect(text(DaemonLine.encoded(DaemonReply.refused())) == "{\"status\":64}\n")
        #expect(text(DaemonLine.encoded(DaemonReply.done)) == "{\"status\":0}\n")
    }

    // MARK: The line

    @Test func lineIsReadWithoutItsEndHoweverItIsCut() async {
        #expect(await DaemonLine.read(from: stream(["{\"ask\":\"hello\"}\n"]), within: .seconds(5)) == .line(Array("{\"ask\":\"hello\"}".utf8)))
        #expect(await DaemonLine.read(from: stream(["{\"ask\":", "\"hel", "lo\"}", "\nmore"]), within: .seconds(5)) == .line(Array("{\"ask\":\"hello\"}".utf8)))
    }

    @Test func lineOfTheMostBytesIsReadAndOneByteMoreIsTooLong() async {
        let longest = String(repeating: "a", count: DaemonLine.maxLength)

        #expect(await DaemonLine.read(from: stream([longest + "\n"]), within: .seconds(5)) == .line(Array(longest.utf8)))
        #expect(await DaemonLine.read(from: stream([longest + "a\n"]), within: .seconds(5)) == .tooLong)
        // Without an end it is too long once it could not be a line any more, and
        // is not waited for.
        #expect(await DaemonLine.read(from: stream([longest, "a"], ends: false), within: .seconds(5)) == .tooLong)
    }

    @Test func connectionThatEndsBeforeALineIsWholeSaysSo() async {
        #expect(await DaemonLine.read(from: stream(["{\"ask\""]), within: .seconds(5)) == .ended)
        #expect(await DaemonLine.read(from: stream([]), within: .seconds(5)) == .ended)
    }

    @Test func lineThatDoesNotComeIsWaitedForNoLongerThanTheLimit() async {
        #expect(await DaemonLine.read(from: stream(["{\"ask\""], ends: false), within: .milliseconds(50)) == .nothingInTime)
    }

    // MARK: The socket

    @Test func daemonOfABuildListensInThatBuildsFolder() {
        let sockets = SessionSockets(base: "/var/folders/ab/cdef/T")

        #expect(DaemonSocket.path(of: .release, in: sockets) == "/var/folders/ab/cdef/T/hangar/daemon")
        #expect(DaemonSocket.path(of: .debug, in: sockets) == "/var/folders/ab/cdef/T/hangar-debug/daemon")
        #expect(DaemonSocket.path(of: .debug).utf8.count <= SessionSocket.maxPathLength)
    }

    // MARK: The build

    @Test func buildIsTheSameForTheSameFileAndAnotherOnceTheFileIsReplaced() throws {
        let folder = try TemporaryFolder()
        let program = folder.url.appending(path: "Hangar")

        try Data("one".utf8).write(to: program)

        let first = try #require(ProgramBuild(executable: program.path))

        #expect(ProgramBuild(executable: program.path) == first)

        // An update: the old file is moved aside, and a new one is at the path.
        try FileManager.default.moveItem(at: program, to: folder.url.appending(path: "Hangar.old"))
        try Data("two".utf8).write(to: program)

        #expect(ProgramBuild(executable: program.path) != first)
        #expect(ProgramBuild(executable: folder.url.appending(path: "Hangar.old").path) == first)
    }

    /// The program only loads Hangar's code from the framework in the app: a build
    /// whose framework was written again is another build, also when the program
    /// stayed the same file.
    @Test func buildOfTheProgramFollowsTheFrameworkWithTheCode() throws {
        let folder = try TemporaryFolder()
        let macOS = folder.url.appending(path: "MacOS")
        let program = macOS.appending(path: "Hangar")
        let library = macOS.appending(path: ProgramBuild.codeFromProgramFolder).standardizedFileURL

        try FileManager.default.createDirectory(at: macOS, withIntermediateDirectories: true)
        try FileManager.default.createDirectory(at: library.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data("stub".utf8).write(to: program)

        let alone = try #require(ProgramBuild(executable: program.path))

        try Data("code".utf8).write(to: library)

        let first = try #require(ProgramBuild(executable: program.path))

        try FileManager.default.removeItem(at: library)
        try Data("newer code".utf8).write(to: library)

        let second = try #require(ProgramBuild(executable: program.path))

        #expect(first != alone)
        #expect(second != first)
    }

    @Test func buildOfAProgramThatIsNotThereIsNotRead() throws {
        let folder = try TemporaryFolder()

        #expect(ProgramBuild(executable: folder.url.appending(path: "Hangar").path) == nil)
    }
}
