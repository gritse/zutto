//
//  StoreSendingTests.swift
//  ZuttoEngineTests
//

import Foundation
import Testing
@testable import ZuttoClient
@testable import ZuttoEngine
@testable import ZuttoProtocol
import ZuttoSSH

/// Messages with files, through the store as a screen sends them: the files go to a
/// played machine, whose program the test plays, and what is pasted is what the
/// terminal's library was asked.
@MainActor
@Suite(.timeLimit(.minutes(2)))
final class StoreSendingTests {
    private let bench = Bench()
    private let folder = FileManager.default.temporaryDirectory.appending(path: "zutto-sending-\(UUID().uuidString.prefix(8))")
    private var store: ZuttoStore?

    private static let host = "workshop.example"
    private static let session = "00000000-0000-4000-8000-0000000000A1"
    private static let workspace = "00000000-0000-4000-8000-0000000000B1"

    init() throws {
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    }

    deinit {
        try? FileManager.default.removeItem(at: folder)
    }

    /// A tab that is open and attached, in which Claude Code runs, or a shell.
    private func opened(runsClaudeCode: Bool = true) async throws -> TabTerminal {
        let agent = bench.agents[Self.host].agent

        agent.catalog = Catalog(
            id: "C0000000-0000-4000-8000-00000000000B",
            revision: 7,
            workspaces: [CatalogWorkspace(id: Self.workspace, number: 1, name: "Work")],
            sessions: [CatalogSession(id: Self.session, socket: "/tmp/zutto/first", workspace: Self.workspace)]
        )
        agent.statuses = runsClaudeCode ? [Self.session: [CatalogProgramStatus(id: "", state: "idle", app: "claude-code")]] : [:]

        let store = await bench.store()
        let id = try #require(store.addAndSave(.sample()))

        self.store = store

        #expect(await eventually { bench.ssh.held == 1 })
        bench.ssh.answer(.loggedIn)

        let machine = try #require(store.machine(id))
        let tab = WorkspaceTab.ID(machine: id, session: Self.session)

        #expect(await eventually { machine.standing == .connected && store.tab(tab)?.runsClaudeCode == runsClaudeCode })

        let terminal = store.terminal(for: tab)

        terminal.appeared(in: 1, shownBy: bench.terminals)
        try shell().onPainted()

        #expect(terminal.takesInput)

        return terminal
    }

    private func shell() throws -> FakeTabShell {
        try #require(bench.terminals.shells.last)
    }

    /// What was pasted and pressed, in order.
    private var typed: [FakeTabShell.Call] {
        (bench.terminals.shells.last?.calls ?? []).filter {
            switch $0 {
            case .paste, .press, .type: true
            default: false
            }
        }
    }

    private func file(_ name: String, bytes: Int = 5) throws -> MessageAttachment {
        let file = folder.appending(path: name)

        try Data(repeating: 7, count: bytes).write(to: file)

        return MessageAttachment(file: file, name: name)
    }

    /// The programs that keep files on the machine, or remove them, in order.
    private func programs(_ word: String) -> [FakeSSHProgram] {
        guard let link = bench.ssh.links.last else {
            return []
        }

        return zip(link.ran, link.programs).filter { $0.0.line.contains(word) }.map(\.1)
    }

    /// The machine hears the file that is sent as the one of this number, from 1, says
    /// something of it, and then answers behind it.
    private func hears(_ number: Int, then say: (FakeSSHProgram) -> Void) async throws {
        #expect(await eventually { programs("zutto-image").count == number })

        let link = try #require(bench.ssh.links.last)
        let program = try #require(programs("zutto-image").last)

        // How far away it is, and then the one piece the file is sent in.
        link.prove(true)
        #expect(await eventually { !program.sent.isEmpty })
        say(program)
        link.prove(true)
    }

    private func keeps(_ number: Int, as path: String) async throws {
        try await hears(number) { program in
            program.output(Array("Welcome!\n\(path)\n".utf8))
            program.end(.exited(0))
        }
    }

    /// The pause after a paste is over.
    private func pauses() async {
        #expect(await eventually { bench.timing.waits.last == MessageSender.pause && bench.timing.waiting > 0 })
        bench.timing.elapse(MessageSender.pause)
    }

    @Test func eachPictureIsAPasteOfItsOwnThenTheWordsThenReturn() async throws {
        let terminal = try await opened()

        #expect(terminal.send("what is this?", with: [try file("a.png"), try file("b.jpg")]))
        #expect(terminal.sending == .uploading(file: 0, of: 2, part: 0))

        try await keeps(1, as: "/run/a.png")
        #expect(await eventually { terminal.sending == .uploading(file: 0, of: 2, part: 1) })
        #expect(typed.isEmpty)

        try await keeps(2, as: "/run/b.jpg")
        #expect(await eventually { terminal.sending == .pasting })
        #expect(await eventually { typed == [.paste("/run/a.png")] })

        await pauses()
        #expect(await eventually { typed.count == 2 })
        await pauses()
        #expect(await eventually { typed.count == 3 })
        await pauses()
        #expect(await eventually { terminal.sending == .sent(pressedReturn: true) })

        #expect(typed == [.paste("/run/a.png"), .paste("/run/b.jpg"), .paste(" what is this?"), .press(.enter, [])])

        terminal.sending = nil
        #expect(terminal.sending == nil)
    }

    @Test func aPictureWithoutWordsHasTwoPausesBeforeReturn() async throws {
        let terminal = try await opened()

        terminal.send("", with: [try file("a.png")])
        try await keeps(1, as: "/run/a.png")
        #expect(await eventually { typed == [.paste("/run/a.png")] })

        await pauses()
        #expect(await eventually { bench.timing.waits.suffix(2) == [MessageSender.pause, MessageSender.pause] })
        #expect(typed.count == 1)

        await pauses()
        #expect(await eventually { terminal.sending == .sent(pressedReturn: true) })
        #expect(typed == [.paste("/run/a.png"), .press(.enter, [])])
    }

    @Test func aShellGetsAllOfItAtOnceAndNoReturn() async throws {
        let terminal = try await opened(runsClaudeCode: false)

        terminal.send("ls -l", with: [try file("a.png")])
        try await keeps(1, as: "/run/it's here/a.png")

        #expect(await eventually { terminal.sending == .sent(pressedReturn: false) })
        #expect(typed == [.paste(#"'/run/it'\''s here/a.png' ls -l"#)])
    }

    @Test func whatTheMachineDoesNotKeepIsSaidAndTheOthersAreRemoved() async throws {
        let terminal = try await opened()

        terminal.send("look", with: [try file("a.png"), try file("b.png")])
        try await keeps(1, as: "/run/a.png")

        try await hears(2) { program in
            program.complain("sh: no space left\n")
            program.end(.exited(74))
        }

        #expect(await eventually { terminal.sending == .failed(SendingFailure(.refused, said: "sh: no space left")) })
        #expect(await eventually { programs("rm -f -- '/run/a.png'").count == 1 })
        #expect(typed.isEmpty)

        // And it can be sent again.
        #expect(terminal.send("look", with: [try file("a.png")]))
    }

    @Test func aMessageThatIsStoppedIsNotSent() async throws {
        let terminal = try await opened()

        terminal.send("look", with: [try file("a.png"), try file("b.png")])
        try await keeps(1, as: "/run/a.png")
        #expect(await eventually { programs("zutto-image").count == 2 })

        // Another one waits until this one is over.
        #expect(!terminal.send("more", with: [try file("c.png")]))

        terminal.stopSending()

        #expect(terminal.sending == nil)

        // Nothing of the second one is sent any more, and the first one goes.
        try #require(bench.ssh.links.last).prove(true)

        #expect(await eventually { programs("zutto-image")[1].isClosed })
        #expect(programs("zutto-image")[1].sent.isEmpty)
        #expect(await eventually { programs("rm -f -- '/run/a.png'").count == 1 })
        #expect(typed.isEmpty)
        #expect(terminal.sending == nil)
    }

    @Test func aTabThatWasLeftMeanwhileGetsNothing() async throws {
        let terminal = try await opened()

        terminal.send("look", with: [try file("a.png")])
        #expect(await eventually { programs("zutto-image").count == 1 })

        terminal.disappeared(from: 1)
        #expect(await eventually { !terminal.takesInput })

        try await keeps(1, as: "/run/a.png")

        #expect(await eventually { terminal.sending == .failed(SendingFailure(.tabNotOpen)) })
        #expect(await eventually { programs("rm -f -- '/run/a.png'").count == 1 })
        #expect(typed.isEmpty)
    }

    @Test func aTabThatIsLeftBetweenTwoPastesSaysThatAPartIsThere() async throws {
        let terminal = try await opened()

        terminal.send("look", with: [try file("a.png")])
        try await keeps(1, as: "/run/a.png")
        #expect(await eventually { typed.count == 1 })

        terminal.disappeared(from: 1)
        #expect(await eventually { !terminal.takesInput })
        await pauses()

        #expect(await eventually { terminal.sending == .failed(SendingFailure(.cutShort)) })
        #expect(programs("rm -f -- '").isEmpty)
    }

    /// Told once, by the engine itself, however it ends.
    @Test func whoeverSentAMessageIsToldWhenItIsOver() async throws {
        let terminal = try await opened(runsClaudeCode: false)
        var ends: [MessageSending?] = []

        #expect(terminal.send("look", with: [try file("a.png")]) { ends.append($0) })
        #expect(await eventually { programs("zutto-image").count == 1 })

        // One that is refused tells nothing, and leaves the first one's to it.
        #expect(!terminal.send("more", with: [try file("b.png")]) { _ in ends.append(.pasting) })

        terminal.stopSending()
        #expect(ends == [nil])

        #expect(terminal.send("look", with: [try file("c.png")]) { ends.append($0) })
        try #require(bench.ssh.links.last).prove(true)
        try await keeps(2, as: "/run/c.png")
        #expect(await eventually { ends.count == 2 })

        let gone = MessageAttachment(file: folder.appending(path: "gone.png"), name: "gone.png")

        #expect(terminal.send("look", with: [gone]) { ends.append($0) })
        #expect(await eventually { ends.count == 3 })
        #expect(ends == [nil, .sent(pressedReturn: false), .failed(SendingFailure(.unreadable))])
    }

    @Test func aFileThatIsGoneOrTooLargeIsSaid() async throws {
        let terminal = try await opened()
        let gone = MessageAttachment(file: folder.appending(path: "gone.png"), name: "gone.png")

        terminal.send("look", with: [gone])
        #expect(await eventually { terminal.sending == .failed(SendingFailure(.unreadable)) })

        terminal.send("look", with: [try file("large.pdf", bytes: MessageAttachment.byteLimit + 1)])
        #expect(await eventually { terminal.sending == .failed(SendingFailure(.tooLarge)) })
        #expect(programs("zutto-image").isEmpty)
    }

    @Test(arguments: [
        ("why?", ["/a.png|p", "/b.pdf|f"], ["/a.png", " /b.pdf why?"]),
        ("", ["/a.png|p", "/b.png|p"], ["/a.png", "/b.png"]),
        ("  why?\n", ["/b.pdf|f"], ["/b.pdf why?"]),
    ])
    func filesThatAreNoPicturesGoWithTheWords(text: String, files: [String], parts: [String]) {
        let files = files.map { $0.split(separator: "|") }.map { (path: String($0[0]), isPicture: $0[1] == "p") }

        #expect(MessageSender.parts(of: text, with: files, forClaudeCode: true) == parts)
    }

    @Test func piecesGrowWhileTheMachineAnswersFastAndShrinkWhenItIsSlow() {
        var pace = UploadPace()

        // Far away, which is no slow line.
        pace.took(.milliseconds(300))
        #expect(pace.size == UploadPace.smallest)

        for _ in 0..<10 {
            pace.took(.milliseconds(330))
        }

        #expect(pace.size == UploadPace.largest)

        pace.took(.milliseconds(600))
        #expect(pace.size == UploadPace.largest)

        pace.took(.seconds(2))
        #expect(pace.size == UploadPace.largest / 2)
    }
}
