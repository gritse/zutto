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

extension TabTerminal {
    /// Writes a message with files into the tab's field and sends it, as a screen does.
    @discardableResult
    fileprivate func send(_ text: String, with files: [MessageAttachment]) -> Bool {
        owner?.messages.write(text, with: files, in: id)

        return sendMessage()
    }
}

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
        await tabIsWaitedForInVain()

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

    // MARK: A tab that takes no input for a moment

    private func tabIsWaitedFor() async {
        #expect(await eventually { bench.timing.waits.last == MessageSender.inputLimit && bench.timing.waiting > 0 })
    }

    private func tabIsWaitedForInVain() async {
        await tabIsWaitedFor()
        bench.timing.elapse(MessageSender.inputLimit)
    }

    /// The phone's network changed as the last file arrived, and the connection is asked whether
    /// it still is: all files were removed, and had to go once more.
    @Test func aMessageWaitsWhileItsConnectionProvesItself() async throws {
        let terminal = try await opened()
        let link = try #require(bench.ssh.links.last)

        terminal.send("look", with: [try file("a.png")])

        try await hears(1) { program in
            program.output(Array("/run/a.png\n".utf8))
            program.end(.exited(0))
            bench.network.change()
        }

        await tabIsWaitedFor()

        #expect(!terminal.takesInput)
        #expect(typed.isEmpty)

        // It can still be stopped.
        #expect(terminal.sending == .uploading(file: 0, of: 1, part: 1))

        link.prove(true)

        #expect(await eventually { typed == [.paste("/run/a.png")] })

        // And again between two parts, in the same attach.
        bench.network.change()
        #expect(await eventually { !terminal.takesInput })
        await pauses()
        await tabIsWaitedFor()
        link.prove(true)

        #expect(await eventually { typed == [.paste("/run/a.png"), .paste(" look")] })
        await pauses()

        #expect(await eventually { terminal.sending == .sent(pressedReturn: true) })
        #expect(programs("rm -f -- '").isEmpty)
        #expect(terminal.refusedInputs == 0)
    }

    @Test func aMessageThatWaitsForItsTabCanBeStopped() async throws {
        let terminal = try await opened()

        terminal.send("look", with: [try file("a.png")])
        #expect(await eventually { programs("zutto-image").count == 1 })
        terminal.disappeared(from: 1)
        try await keeps(1, as: "/run/a.png")
        await tabIsWaitedFor()

        terminal.stopSending()

        #expect(terminal.sending == nil)
        #expect(field(of: terminal)?.state == .written)
        #expect(await eventually { programs("rm -f -- '/run/a.png'").count == 1 })

        // Its time runs out, which nobody waits for any more.
        bench.timing.elapse(MessageSender.inputLimit)
        #expect(terminal.sending == nil)
        #expect(typed.isEmpty)
    }

    /// The shell would run the words with the Return.
    @Test(arguments: [1, 2])
    func nothingMoreIsTypedOnceClaudeCodeEnded(afterParts count: Int) async throws {
        let terminal = try await opened()
        let store = try #require(store)

        terminal.send("rm -r build", with: [try file("a.png")])
        try await keeps(1, as: "/run/a.png")
        #expect(await eventually { typed.count == 1 })

        if count == 2 {
            await pauses()
            #expect(await eventually { typed.count == 2 })
        }

        bench.agents[Self.host].agent.happen(.status([Self.session: []]))
        #expect(await eventually { store.tab(terminal.id)?.runsClaudeCode == false })
        await pauses()

        #expect(await eventually { terminal.sending == .failed(SendingFailure(.cutShort)) })
        #expect(typed.count == count)
        #expect(!typed.contains(.press(.enter, [])))
        #expect(field(of: terminal)?.text == "rm -r build")
    }

    /// What the machine sees in front of the tab, with Claude Code's status as it was.
    private func sees(_ facts: CatalogFacts, in terminal: TabTerminal) async throws {
        let store = try #require(store)

        bench.agents[Self.host].agent.happen(.facts([Self.session: facts]))
        #expect(await eventually { store.state.catalog?.machines[terminal.id.machine.catalog]?.facts[Self.session] == facts })
        #expect(store.tab(terminal.id)?.runsClaudeCode == true)
    }

    private nonisolated static let shellInFront = CatalogFacts(executable: "/bin/zsh", pid: 1, atPrompt: true)
    private nonisolated static let claudeCodeInFront = CatalogFacts(executable: "/opt/claude", pid: 2, atPrompt: false)

    /// A program that is killed says nothing any more, so its status stays, and only what the
    /// machine sees in front says that the shell has the tab back.
    @Test(arguments: [1, 2])
    func nothingMoreIsTypedOnceClaudeCodeWasKilled(afterParts count: Int) async throws {
        let terminal = try await opened()

        try await sees(Self.claudeCodeInFront, in: terminal)
        terminal.send("rm -r build", with: [try file("a.png")])
        try await keeps(1, as: "/run/a.png")
        #expect(await eventually { typed.count == 1 })

        if count == 2 {
            await pauses()
            #expect(await eventually { typed.count == 2 })
        }

        try await sees(Self.shellInFront, in: terminal)
        await pauses()

        #expect(await eventually { terminal.sending == .failed(SendingFailure(.cutShort)) })
        #expect(typed.count == count)
        #expect(!typed.contains(.press(.enter, [])))
        #expect(field(of: terminal)?.text == "rm -r build")
    }

    /// Killed, or ended by itself, while the files go: nothing is pasted, as some shells run each line
    /// of a paste, and what the machine kept goes.
    @Test(arguments: [true, false])
    func nothingIsPastedWhereClaudeCodeEndedDuringTheUpload(isKilled: Bool) async throws {
        let terminal = try await opened()
        let store = try #require(store)

        try await sees(Self.claudeCodeInFront, in: terminal)
        terminal.send("rm -r build", with: [try file("a.png")])
        #expect(await eventually { programs("zutto-image").count == 1 })

        if isKilled {
            try await sees(Self.shellInFront, in: terminal)
        } else {
            bench.agents[Self.host].agent.happen(.status([Self.session: []]))
            #expect(await eventually { store.tab(terminal.id)?.runsClaudeCode == false })
        }

        try await keeps(1, as: "/run/a.png")

        #expect(await eventually { terminal.sending == .failed(SendingFailure(.claudeCodeGone)) })
        #expect(typed.isEmpty)
        #expect(field(of: terminal)?.text == "rm -r build")
        #expect(field(of: terminal)?.files == ["a.png"])
        #expect(await eventually { programs("rm -f -- '/run/a.png'").count == 1 })
    }

    /// Known before it sets out: it stays in the field, with files or without, until Claude Code runs again.
    @Test(arguments: [true, false])
    func aMessageDoesNotSetOutWhereClaudeCodeIsGone(hasFiles: Bool) async throws {
        let terminal = try await opened()

        try await sees(Self.claudeCodeInFront, in: terminal)
        try await sees(Self.shellInFront, in: terminal)
        #expect(!terminal.send("rm -r build", with: hasFiles ? [try file("a.png")] : []))

        #expect(terminal.sending == .failed(SendingFailure(.claudeCodeGone)))
        #expect(typed.isEmpty)
        #expect(programs("zutto-image").isEmpty)
        #expect(field(of: terminal)?.state == .written)
        #expect(field(of: terminal)?.text == "rm -r build")

        try await sees(Self.claudeCodeInFront, in: terminal)

        if !hasFiles {
            #expect(terminal.sendMessage())
            #expect(typed == [.paste("rm -r build"), .press(.enter, [])])
            #expect(terminal.sending == nil)
        }
    }

    /// A Claude Code that lives gets its Return, whatever its machine says. Where the shell has no job control,
    /// as one that starts it from the end of `.bashrc`, after `set +m` or by a script, the shell is what is seen
    /// in front from its start to its end; and `exec claude` puts it into the shell's own place.
    @Test(arguments: [
        [],
        [CatalogFacts(directory: "/home/kim")],
        [CatalogFacts(pid: 1, atPrompt: true)],
        [CatalogFacts(executable: "/bin/bash", pid: 1, atPrompt: true)],
        [shellInFront, claudeCodeInFront],
        [claudeCodeInFront],
        [claudeCodeInFront, CatalogFacts(executable: "/home/kim/.local/share/claude/versions/2.1.0", pid: 1, atPrompt: true)],
        [claudeCodeInFront, CatalogFacts(executable: "/usr/bin/elvish", pid: 1, atPrompt: true)],
        [claudeCodeInFront, CatalogFacts()],
    ])
    func aLivingClaudeCodeGetsItsReturn(after told: [CatalogFacts]) async throws {
        let terminal = try await opened()

        for facts in told {
            bench.agents[Self.host].agent.happen(.facts([Self.session: facts]))
            #expect(await eventually {
                store?.state.catalog?.machines[terminal.id.machine.catalog]?.facts[Self.session] == (facts == CatalogFacts() ? nil : facts)
            })
        }

        #expect(terminal.send("look", with: []))
        #expect(typed == [.paste("look"), .press(.enter, [])])
        #expect(terminal.sending == nil)

        // And with a picture, whose Return comes at the end.
        terminal.send("and this", with: [try file("a.png")])
        try await keeps(1, as: "/run/a.png")
        #expect(await eventually { typed.count == 3 })
        await pauses()
        #expect(await eventually { typed.count == 4 })
        await pauses()
        #expect(await eventually { terminal.sending == .sent(pressedReturn: true) })
    }

    /// What was seen of one Claude Code is nothing of the next, which may be started otherwise.
    @Test func whatWasSeenGoesWithTheStatus() async throws {
        let terminal = try await opened()
        let agent = bench.agents[Self.host].agent
        let store = try #require(store)

        try await sees(Self.claudeCodeInFront, in: terminal)
        try await sees(Self.shellInFront, in: terminal)
        #expect(store.state.isClaudeCodeGone(from: terminal.id))

        agent.happen(.status([Self.session: []]))
        #expect(await eventually { store.state.fronted.isEmpty })

        agent.happen(.status([Self.session: [CatalogProgramStatus(id: "", state: "idle", app: "claude-code")]]))
        #expect(await eventually { store.tab(terminal.id)?.runsClaudeCode == true })
        #expect(!store.state.isClaudeCodeGone(from: terminal.id))
        #expect(terminal.send("look", with: []))
        #expect(typed == [.paste("look"), .press(.enter, [])])
    }

    /// In a tab that shows itself as a shell the Return is meant, for a command.
    @Test func aCommandForAShellHasItsReturn() async throws {
        let terminal = try await opened(runsClaudeCode: false)
        let store = try #require(store)

        bench.agents[Self.host].agent.happen(.facts([Self.session: Self.shellInFront]))
        #expect(await eventually { store.tab(terminal.id)?.running == .prompt })

        #expect(terminal.send("make", with: []))
        #expect(typed == [.paste("make"), .press(.enter, [])])
        #expect(terminal.sending == nil)
    }

    // MARK: What becomes of the message itself

    /// The message in the tab's field, by its state and its files' names.
    private func field(of terminal: TabTerminal) -> (state: Message.State, text: String, files: [String])? {
        store?.messages.inField(of: terminal.id).map { ($0.state, $0.text, $0.files.map(\.name)) }
    }

    private func isThere(_ file: MessageAttachment) -> Bool {
        FileManager.default.fileExists(atPath: file.file.path)
    }

    /// In a shell the paste and the end come in one turn. Nothing of the tab is on screen that
    /// could move the message on, and it leaves the field all the same.
    @Test(arguments: [true, false])
    func aMessageLeavesItsFieldWhenItWasSentWhateverIsOnScreen(runsClaudeCode: Bool) async throws {
        let terminal = try await opened(runsClaudeCode: runsClaudeCode)
        let picture = try file("a.png")

        #expect(terminal.send("look", with: [picture]))
        #expect(field(of: terminal)?.state == .sending)

        // It is on its way: neither changed nor sent again.
        store?.messages.write("other", with: [], in: terminal.id)
        #expect(field(of: terminal)?.text == "look")
        #expect(!terminal.sendMessage())

        try await keeps(1, as: "/run/a.png")

        if runsClaudeCode {
            #expect(await eventually { typed.count == 1 })
            await pauses()
            #expect(await eventually { typed.count == 2 })
            await pauses()
        }

        #expect(await eventually { terminal.sending == .sent(pressedReturn: runsClaudeCode) })
        #expect(field(of: terminal) == nil)
        #expect(!terminal.sendMessage())

        // Its file is kept until the session answered, as it may come back.
        #expect(isThere(picture))

        bench.timing.elapse(TabTimes().answer)
        try shell().session.giveBack(1)

        #expect(!isThere(picture))
    }

    /// The same message, stopped, then cut off, then left, and then sent: each time it is in the
    /// field again and can be sent, and at last it is gone from there.
    @Test func aMessageThatWasStoppedCutAndLeftIsSentAtLast() async throws {
        let terminal = try await opened(runsClaudeCode: false)
        let picture = try file("a.png")

        #expect(terminal.send("look", with: [picture]))
        #expect(await eventually { programs("zutto-image").count == 1 })
        terminal.stopSending()

        #expect(terminal.sending == nil)
        #expect(field(of: terminal)?.state == .written)
        try #require(bench.ssh.links.last).prove(true)

        // The machine does not keep it.
        #expect(terminal.sendMessage())
        try await hears(2) { $0.end(.exited(74)) }
        #expect(await eventually { terminal.sending?.isUnderWay == false })
        #expect(field(of: terminal)?.state == .written)

        // The tab's screen is closed meanwhile.
        #expect(terminal.sendMessage())
        #expect(await eventually { programs("zutto-image").count == 3 })
        terminal.disappeared(from: 1)
        try await keeps(3, as: "/run/a.png")
        await tabIsWaitedForInVain()
        #expect(await eventually { terminal.sending == .failed(SendingFailure(.tabNotOpen)) })
        #expect(field(of: terminal)?.state == .written)
        #expect(field(of: terminal)?.files == ["a.png"])

        terminal.appeared(in: 1, shownBy: bench.terminals)
        try shell().onPainted()
        #expect(terminal.takesInput)

        #expect(terminal.sendMessage())
        #expect(terminal.sending?.isUnderWay == true)
        try await keeps(4, as: "/run/a.png")

        #expect(await eventually { terminal.sending == .sent(pressedReturn: false) })
        #expect(field(of: terminal) == nil)
        #expect(typed == [.paste("/run/a.png look")])
    }

    /// The connection goes after a part of it was pasted. The person corrects it and sends it
    /// again, and only then is the end of the first try told: nothing comes back.
    @Test func aMessageThatWasCutShortDoesNotComeBackOnceItWasSentAgain() async throws {
        let terminal = try await opened()

        bench.tabClients.holdsItsAnswers = true

        terminal.send("lok", with: [try file("a.png")])
        try await keeps(1, as: "/run/a.png")
        #expect(await eventually { typed.count == 1 })

        terminal.disappeared(from: 1)
        #expect(await eventually { bench.tabClients.awaited == 1 })
        await pauses()
        #expect(await eventually { terminal.sending == .failed(SendingFailure(.cutShort)) })

        terminal.appeared(in: 1, shownBy: bench.terminals)
        try shell().onPainted()
        store?.messages.write("look", with: [], in: terminal.id)
        #expect(terminal.sendMessage())
        #expect(field(of: terminal) == nil)

        // The machine says at last that it cannot tell how the first attach ended.
        bench.tabClients.answer(false)
        #expect(await eventually { store?.state.tab.asked.isEmpty == true })

        #expect(terminal.messageInDoubt == nil)
        #expect(field(of: terminal) == nil)
    }

    /// Another message was sent since: once that took the files of the first one along.
    @Test func aMessageInDoubtComesBackWithItsFilesAlsoWhenAnotherWasSentSince() async throws {
        let terminal = try await opened(runsClaudeCode: false)
        let picture = try file("a.png")

        terminal.send("look", with: [picture])
        try await keeps(1, as: "/run/a.png")
        #expect(await eventually { terminal.sending == .sent(pressedReturn: false) })

        #expect(terminal.send("and then?"))

        let shell = try shell()

        try #require(bench.tabClients.clients[shell.session.number]).lose(.connectionLost)
        shell.onLost()

        #expect(field(of: terminal)?.text == "look")
        #expect(field(of: terminal)?.files == ["a.png"])
        #expect(field(of: terminal)?.state == .written)
        #expect(store?.messages.inField(of: terminal.id)?.mayHaveArrived == true)
        #expect(isThere(picture))
        #expect(terminal.messageInDoubt?.text == "and then?")
    }

    @Test func whatIsWrittenInATabGoesWithIt() async throws {
        let terminal = try await opened()
        let store = try #require(store)
        let picture = try file("a.png")

        store.messages.write("look", with: [picture], in: terminal.id)
        store.remove(terminal.id.machine)

        #expect(store.messages.inField(of: terminal.id) == nil)
        #expect(!isThere(picture))
    }

    /// Nothing is said of it later, over a field that has no such message any more.
    @Test func anUploadEndsWithItsTab() async throws {
        let terminal = try await opened()
        let store = try #require(store)
        let picture = try file("a.png")

        #expect(terminal.send("look", with: [picture]))
        #expect(await eventually { programs("zutto-image").count == 1 })

        // Another Zutto closes it.
        bench.agents[Self.host].agent.happen(.snapshot(Catalog(id: "C0000000-0000-4000-8000-00000000000B", revision: 12)))

        #expect(await eventually { store.messages.inField(of: terminal.id) == nil })
        #expect(terminal.sending == nil)
        #expect(!isThere(picture))

        try #require(bench.ssh.links.last).prove(true)
        #expect(await eventually { programs("zutto-image").allSatisfy(\.isClosed) })
        #expect(terminal.sending == nil)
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
