//
//  DaemonValuesTests.swift
//  HangarRelayTests
//

import Foundation
import Testing
@testable import HangarRelay
@testable import HangarRelayTestSupport

/// What the daemon and whoever asks it write to each other, as values: the requests
/// and the replies as their lines, the line itself with its limit, where the daemon of
/// an agent's build listens, and what tells one build of the agent from another.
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
        #expect(text(DaemonLine.encoded(DaemonRequest.sessions)) == "{\"ask\":\"sessions\"}\n")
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
    @Test func helloIsWrittenWithTheNamesEveryLaterAppReads() {
        let program = "/Users/me/Library/Application Support/Hangar/Agents/bc94/Hangar Agent.app/Contents/MacOS/Hangar Agent"
        let hello = DaemonReply.hello(build: ProgramBuild(text: "bc94"), pid: 412, executable: program)
        let line = "{\"build\":\"bc94\",\"daemon\":2,\"executable\":\"\(program)\",\"pid\":412}"

        #expect(text(DaemonLine.encoded(hello)) == line + "\n")
        #expect(DaemonLine.decoded(DaemonReply.self, from: Array(line.utf8)) == hello)
        #expect(DaemonHello(hello) == DaemonHello(build: "bc94", executable: program, pid: 412))
    }

    @Test func sessionsAreAnsweredAsHowManyWithTheStatusForDone() {
        #expect(text(DaemonLine.encoded(DaemonReply.holding(3))) == "{\"sessions\":3,\"status\":0}\n")
        #expect(DaemonLine.decoded(DaemonReply.self, from: Array("{\"sessions\":0,\"status\":0}".utf8)) == .holding(0))
    }

    @Test func emptyReplyIsReadWithNothingInIt() {
        let reply = DaemonLine.decoded(DaemonReply.self, from: Array("{}".utf8))

        #expect(reply == DaemonReply())
        #expect(reply.map(DaemonHello.init) == DaemonHello())
    }

    @Test func replyWithFieldsThatAreNotKnownIsRead() {
        let line = Array("{\"status\":0,\"pid\":4321,\"windows\":[1,2],\"daemon\":9,\"uptime\":12.5}".utf8)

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

    @Test func daemonOfAnAgentsBuildListensInHangarsBuildsFolderUnderItsBuild() {
        let base = "/var/folders/ab/cdef/T/"
        let agent = ProgramBuild(text: "bc945e6c102b83b836e3e92d5a008b9c773810b5")

        #expect(DaemonSocket.path(of: .release, agent: agent, in: base) == "/var/folders/ab/cdef/T/hangar/daemon-bc945e6c102b83b8")
        #expect(DaemonSocket.path(of: .debug, agent: agent, in: base) == "/var/folders/ab/cdef/T/hangar-debug/daemon-bc945e6c102b83b8")
    }

    /// The longest: a debug build's folder, and a build of a hash of 32 bytes.
    @Test func socketOfAnyDaemonFitsAnAddress() {
        let longest = ProgramBuild(text: String(repeating: "f", count: 64))

        #expect(DaemonSocket.path(of: .debug, agent: longest).utf8.count <= SessionSocket.maxPathLength)
    }

    // MARK: The build

    @Test(arguments: [
        ("bc945e6c102b83b836e3e92d5a008b9c773810b5", true),
        (String(repeating: "0", count: 64), true),
        ("bc945e6c", false),
        ("BC945E6C102B83B836E3E92D5A008B9C773810B5", false),
        (".bc945e6c102b83b836e3e92d5a008b9c773810b5", false),
        ("bc945e6c102b83b836e3e92d5a008b9c773810b5-x", false),
        ("", false),
    ])
    func folderOfACopyIsNamedByABuildAndNothingElse(name: String, isBuild: Bool) {
        #expect(ProgramBuild.isBuild(name) == isBuild)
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
