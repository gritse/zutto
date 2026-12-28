//
//  DemoStoreTests.swift
//  ZuttoEngineTests
//

import Foundation
import Testing
@testable import ZuttoEngine

/// The app's demo: the real store over played machines whose tabs answer.
///
/// One at a time, as every test of a made-up store.
@MainActor
@Suite(.serialized)
struct DemoStoreTests {
    private let store = ZuttoStore.demo()
    private let terminals = FakeTerminals()

    private var world: PlayedWorld {
        get throws { try #require(store.played) }
    }

    private var tabs: [WorkspaceTab] {
        store.machines.flatMap { Self.workspaces(in: $0.items ?? []) }.flatMap(\.tabs)
    }

    private static func workspaces(in items: [ListItem]) -> [Workspace] {
        items.flatMap { item -> [Workspace] in
            switch item {
            case .workspace(let workspace): [workspace]
            case .folder(let folder): workspaces(in: folder.items)
            }
        }
    }

    private func program(in tab: WorkspaceTab.ID) throws -> any PlayedProgram {
        try #require(try world.tabs.programs[tab])
    }

    /// Opens a tab in a surface that shows it, and hands out what a person types into.
    private func open(_ tab: WorkspaceTab.ID) async throws -> (terminal: TabTerminal, session: PlayedTabClient) {
        let terminal = store.terminal(for: tab)
        let world = try world

        terminal.appeared(in: 1, shownBy: terminals)
        #expect(await eventually { world.tabs.client(of: tab) != nil })

        let session = try #require(world.tabs.client(of: tab))

        session.attach()
        terminals.shells.last?.onPainted()
        #expect(await eventually { terminal.takesInput })

        return (terminal, session)
    }

    @Test func bothMachinesAreConnectedAndEverySignalIsThere() async throws {
        #expect(store.isDemo && store.isMadeUp && !store.keepsUnfinished)
        #expect(!ZuttoStore.preview().isDemo)
        #expect(store.machines.map(\.system) == [.mac, .linux])
        #expect(store.machines.allSatisfy { $0.standing == .connected })
        #expect(Set(tabs.compactMap(\.signal)) == [.idle, .working, .finished, .failed, .needsYou])
        #expect(tabs.contains { $0.signal == nil })
        #expect(store.machines.contains { $0.items?.contains { if case .folder = $0 { true } else { false } } == true })

        // It stays so for whoever only looks.
        await store.played?.settle()
        store.played?.timing.pass(.seconds(3600))
        await store.played?.settle()

        #expect(store.machines.allSatisfy { $0.standing == .connected })
        #expect(store.disagreements == [])
    }

    /// The logo of Claude Code is not shown in it, which goes by this.
    @Test func noTabRunsClaudeCode() {
        #expect(tabs.allSatisfy { !$0.runsClaudeCode })
    }

    @Test func aMessageToTheAssistantGoesFromWorkingToFinished() async throws {
        let tab = try #require(tabs.first { $0.signal == .needsYou })
        let (terminal, session) = try await open(tab.id)

        session.write(ArraySlice("Yes\r".utf8))

        #expect(await eventually { tab.signal == .working })

        // The person is back at the list meanwhile, and sees there that it is done.
        terminal.disappeared(from: 1)

        for _ in 0..<2 {
            await store.played?.settle()
            store.played?.timing.pass(DemoAssistant.pause)
        }

        #expect(await eventually { tab.signal == .finished })
        #expect(try program(in: tab.id).text.contains("This assistant is part of the demo"))
    }

    /// Sent as to Claude Code: with its Return, so that it is answered.
    @Test func aPhotoForTheAssistantIsAnswered() async throws {
        let tab = try #require(tabs.first { $0.signal == .needsYou })
        let shell = try #require(tabs.first { $0.label == "zsh" })
        let file = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)

        try Data("a picture".utf8).write(to: file)

        defer { try? FileManager.default.removeItem(at: file) }

        #expect(store.takesMessages(in: tab.id) && !tab.runsClaudeCode)
        #expect(!store.takesMessages(in: shell.id))

        let (terminal, _) = try await open(tab.id)

        store.messages.write("look", with: [MessageAttachment(file: file, name: "a.png")], in: tab.id)
        #expect(terminal.sendMessage())

        for _ in 0..<200 where terminal.sending?.isUnderWay == true {
            store.played?.timing.pass(MessageSender.pause)
            try await Task.sleep(for: .milliseconds(10))
        }

        #expect(terminal.sending == .sent(pressedReturn: true))

        let calls = terminals.shells.last?.calls.filter {
            switch $0 {
            case .paste, .press: true
            default: false
            }
        }

        #expect(calls?.count == 3)
        #expect(calls?[1] == .paste(" look"))
        #expect(calls?.last == .press(.enter, []))
    }

    /// A machine that is given another address is the one it was.
    @Test func aMachineWithAnotherAddressKeepsItsTabs() async throws {
        let machine = try #require(store.machines.first)
        let before = machine.workspaces?.map(\.label)
        var draft = MachineDraft(machine)

        draft.host = "studio.local"
        #expect(store.change(machine.id, to: draft))
        #expect(await eventually { machine.host == "studio.local" && machine.standing == .connected && machine.workspaces?.map(\.label) == before })
        #expect(machine.hostKeyQuestion == nil)
    }

    /// The files of its messages are found again by a run that did not make them.
    @Test func whatADemoLeftIsRemoved() throws {
        let kept = try store.messages.files.keep(Data("a picture".utf8), id: UUID(), name: "a.png")

        #expect(kept.file.path.hasPrefix(MessageFiles.madeUp.path))
        #expect(FileManager.default.fileExists(atPath: kept.file.path))

        store.removeFilesOfTheDemo()
        #expect(!FileManager.default.fileExists(atPath: kept.file.path))
    }

    /// A store of the person's has the files of what they did not send yet.
    @Test func anyOtherStoreKeepsItsFiles() async throws {
        let folder = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString, directoryHint: .isDirectory)

        defer { try? FileManager.default.removeItem(at: folder) }

        // In a folder as the phone's own, and a preview's.
        for store in [ZuttoStore.preview(keepingUnfinishedIn: folder), .preview()] {
            let kept = try store.messages.files.keep(Data("a picture".utf8), id: UUID(), name: "a.png")

            store.removeFilesOfTheDemo()
            #expect(FileManager.default.fileExists(atPath: kept.file.path))
        }
    }

    @Test func aProgramIsEndedWithControlC() async throws {
        let tab = try #require(tabs.first { $0.label == "npm run dev" })

        try await open(tab.id).session.write([0x03])

        #expect(await eventually { tab.signal == nil && tab.running == .prompt && tab.label == "zsh" })
    }

    /// A new tab has a shell too, in its folder, and shows what it showed when it is opened again.
    @Test func aNewTabAnswersAndKeepsWhatItShowed() async throws {
        let workspace = try #require(store.machines.first?.workspaces?.first)
        let made = try #require(store.newTab(in: workspace.id, startingIn: "/Users/kim/weather"))

        // Called what the shells beside it are, and not after its folder.
        #expect(await eventually { store.tab(made)?.phase == .running && store.tab(made)?.label == "zsh" })
        #expect(store.tab(made)?.running == .prompt)

        let (terminal, session) = try await open(made)

        session.write(ArraySlice("pwd\r".utf8))
        #expect(try program(in: made).lines.contains("/Users/kim/weather"))

        terminal.disappeared(from: 1)
        _ = try await open(made)
        #expect(try program(in: made).lines.contains("/Users/kim/weather"))
    }

    /// Nothing is contacted, so there is no host key to compare: it was asked for one, with a command to look it up.
    @Test func aMachineIsAddedWithoutAQuestion() async throws {
        var draft = MachineDraft()

        draft.name = "Attic"
        draft.host = "attic.local"
        draft.user = "robin"

        let id = try #require(store.addAndSave(draft))
        let machine = try #require(store.machine(id))

        var wasAsked = false

        #expect(await eventually {
            wasAsked = wasAsked || machine.hostKeyQuestion != nil

            return machine.standing == .connected && machine.workspaces?.isEmpty == false
        })
        #expect(!wasAsked)

        let tab = try #require(machine.workspaces?.first?.tabs.first)

        _ = try await open(tab.id)
        #expect(try program(in: tab.id).text.contains("robin@attic:~ $ "))
    }
}
