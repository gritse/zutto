//
//  RealUploadTests.swift
//  ZuttoEngineLiveTests
//

#if os(macOS)
import Foundation
import Testing
@testable import ZuttoClient
@testable import ZuttoEngine
@testable import ZuttoProtocol
import ZuttoSSH

/// A file that goes to a real machine beside what is typed there, over a slow network.
///
/// They run only when `ZUTTO_ENGINE_AGENT` names the program to test with, as `RealTabTests`.
@MainActor
@Suite(.serialized, .enabled(if: RealAgent.program != nil, "ZUTTO_ENGINE_AGENT names no zutto-session to test against"), .timeLimit(.minutes(4)))
struct RealUploadTests {
    /// A shell under which something prints all the time, as Claude Code does while it works.
    private static let shell = """
        #!/bin/sh
        export PS1='ready> '
        export HISTFILE=/dev/null
        cd /tmp
        (while :; do printf '~'; sleep 0.1; done) &
        exec /bin/sh -i

        """

    /// Connects, and opens the one tab there is.
    private func tab(
        on made: RealAgent,
        behind network: TestNetwork,
        in terminals: HeadlessTerminals
    ) async throws -> (terminal: TabTerminal, other: RemoteAgentChannel) {
        try await made.connect(behind: network)

        let other = try await made.anotherZutto().channel
        let workspace = UUID().uuidString

        other.send(.create(id: 1, CatalogWorkspace(id: workspace, number: 1, name: "Work")))
        other.send(.create(id: 2, session: UUID().uuidString, in: workspace, name: "shell"))
        #expect(await made.eventually { made.machine.workspaces?.first?.tabs.count == 1 })

        let terminal = made.store.terminal(for: try #require(made.machine.workspaces?.first?.tabs.first).id)

        terminal.appeared(in: 1, shownBy: terminals)
        #expect(await made.eventually { terminal.takesInput && terminals.newest?.printed.contains("ready> ") == true })

        return (terminal, other)
    }

    /// The keys wait behind the file on the one connection. Each piece of it is waited for, and
    /// what the program prints is no word of the piece: taken for one, the pieces grew and piled
    /// up, and a key took many seconds.
    ///
    /// The network holds back more than a real one of this speed, so the times are for comparing
    /// two runs and no measure of a phone's.
    @Test func aKeyArrivesSoonWhileAFileGoesUpASlowNetwork() async throws {
        let made = try await RealAgent(sessions: Self.shell)
        let network = try TestNetwork(before: made.sshd)
        let terminals = HeadlessTerminals()
        let (terminal, other) = try await tab(on: made, behind: network, in: terminals)
        let tab = terminal.id

        func printed() -> String {
            terminals.newest?.printed ?? ""
        }

        let bytes = Data((0..<800_000).map { UInt8(truncatingIfNeeded: $0 &* 31 &+ $0 >> 8) })
        let picture = try made.store.messages.files.keep(bytes, id: UUID(), name: "photo.png")

        // 400 kbit/s.
        try network.become("slow 20 50000")

        made.store.messages.write("", with: [picture], in: tab)
        #expect(terminal.sendMessage())

        var waits: [Duration] = []
        let begin = ContinuousClock.now

        // One key after the other, each once the one before was echoed.
        while terminal.sending?.isUnderWay == true {
            let echoed = printed().count { $0 == "Q" }
            let typed = ContinuousClock.now

            #expect(terminal.press(.character("Q")))
            #expect(await made.eventually(within: .seconds(60)) { printed().count { $0 == "Q" } > echoed })
            waits.append(ContinuousClock.now - typed)

            try await Task.sleep(for: .milliseconds(200))
        }

        let longest = try #require(waits.max())

        print("timing: \(waits.count) keys beside a file of \(bytes.count) bytes, which took \(ContinuousClock.now - begin); the longest wait was \(longest), the median \(waits.sorted()[waits.count / 2])")

        try network.become("pass")

        #expect(terminal.sending == .sent(pressedReturn: false))
        #expect(waits.count > 5)
        #expect(longest < .seconds(3))

        // It arrived whole, and is removed here, as the machine would do after a day.
        #expect(await made.eventually { printed().replacing("~", with: "").contains(".png") })

        // Between what the other program printed.
        let shown = printed().filter { !$0.isWhitespace && $0 != "~" }
        let path = try #require(shown.matches(of: #/\/(?:[\w.\-]+\/)+image-[\w\-]+\.png/#).last.map { String($0.output) })
        let file = URL(filePath: path)

        #expect(try Data(contentsOf: file) == bytes)
        try? FileManager.default.removeItem(at: file)

        other.disconnect()
        await made.end()
    }

    /// The machine's answer behind a piece waits behind all that was printed before it, for
    /// longer than a machine is silent that is gone. The connection lives, and so does the file.
    @Test func aFileArrivesBesideAProgramThatPrintsWithoutEnd() async throws {
        let made = try await RealAgent(sessions: Self.shell)
        let network = try TestNetwork(before: made.sshd)
        let terminals = HeadlessTerminals()
        let (terminal, other) = try await tab(on: made, behind: network, in: terminals)
        let asker = try #require(made.store.connections.asker(for: terminal.id.machine))

        #expect(await asker.whenOpen() == nil)
        try network.become("slow 20 25000")
        #expect(terminal.send("yes"))
        try await Task.sleep(for: .seconds(5))

        let begin = ContinuousClock.now
        let isAnswered = await asker.answers(silence: FileUpload.answerLimit, within: FileUpload.longestAnswer)

        print("timing: an answer beside a program that prints without end took \(ContinuousClock.now - begin)")
        #expect(isAnswered)

        try network.become("pass")

        other.disconnect()
        await made.end()
    }
}
#endif
