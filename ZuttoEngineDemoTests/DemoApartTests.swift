//
//  DemoApartTests.swift
//  ZuttoEngineDemoTests
//

import Foundation
import Testing
@testable import ZuttoEngine
@testable import ZuttoTerminal

/// The app's demo, in an app that has what is real: whatever is done in the demo, the app's files,
/// its keychain and its settings are as they were. No other test sees that, as only an app has a
/// keychain and a folder of its own.
@MainActor
@Suite(.serialized)
struct DemoApartTests {
    /// Everything the app keeps: each file with its size and when it was written, and the keychain's
    /// items.
    private struct Kept: Equatable {
        var files: [String: String] = [:]
        var items: [KeychainItem: Item] = [:]
        var settings = ""

        enum Item: Equatable {
            case found(Data)
            case nothing
        }
    }

    private static func kept() async -> Kept {
        var kept = Kept()

        for folder in [URL.applicationSupportDirectory, .cachesDirectory, .documentsDirectory, .temporaryDirectory] {
            let files = FileManager.default.enumerator(at: folder, includingPropertiesForKeys: [.fileSizeKey, .contentModificationDateKey])

            while let file = files?.nextObject() as? URL {
                let values = try? file.resourceValues(forKeys: [.fileSizeKey, .contentModificationDateKey, .isDirectoryKey])

                if values?.isDirectory == false {
                    kept.files[file.path] = "\(values?.fileSize ?? -1), \(values?.contentModificationDate?.timeIntervalSince1970 ?? 0)"
                }
            }
        }

        let keychain = SystemKeychain(sharedGroup: Bundle.main.object(forInfoDictionaryKey: "ZuttoPushGroup") as? String)

        for item in KeychainItem.allCases {
            if case .found(let data) = await keychain.read(item) {
                kept.items[item] = .found(data)
            } else {
                kept.items[item] = .nothing
            }
        }

        kept.settings = "\(UserDefaults.standard.persistentDomain(forName: Bundle.main.bundleIdentifier ?? "") ?? [:])"

        return kept
    }

    private func eventually(_ isSo: () -> Bool) async -> Bool {
        for _ in 0..<1000 {
            if isSo() {
                return true
            }

            try? await Task.sleep(for: .milliseconds(10))
        }

        return false
    }

    @Test func whatIsRealIsUntouched() async throws {
        // The app's own store has written its key by then.
        #expect(await eventually { ZuttoStore.live.phoneKey != .making })
        try await Task.sleep(for: .seconds(1))

        let before = await Self.kept()

        // Nobody wants to be told anything in the test app, so there is nothing for an extension.
        #expect(before.items[.phoneKey] != .nothing)
        #expect(before.items[.installation] != .nothing)
        #expect(before.items[.push] == .nothing)

        try await useADemo()
        try await Task.sleep(for: .seconds(1))

        let after = await Self.kept()

        #expect(after == before)
        #expect(ZuttoStore.live.machines.isEmpty)
    }

    /// Adds a machine, types, sends a file and leaves a form, and lets go of all of it.
    private func useADemo() async throws {
        let store = ZuttoStore.demo()
        var draft = MachineDraft()

        draft.name = "Attic"
        draft.host = "attic.local"
        draft.user = "kim"
        store.newMachineForm = draft

        let id = try #require(store.add(draft))

        store.save(id)

        let machine = try #require(store.machine(id))

        #expect(await eventually { machine.standing == .connected && machine.workspaces?.isEmpty == false })

        let tab = try #require(machine.workspaces?.first?.tabs.first)
        let terminal = store.terminal(for: tab.id)
        let terminals = FakeTerminals()

        terminal.appeared(in: 1, shownBy: terminals)
        #expect(await eventually { !terminals.shells.isEmpty })
        terminals.shells.last?.onPainted()
        #expect(await eventually { terminal.takesInput })
        #expect(terminal.type("ls\r"))

        let file = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)

        try Data("a picture".utf8).write(to: file)

        defer { try? FileManager.default.removeItem(at: file) }

        store.messages.write("look", with: [MessageAttachment(file: file, name: "a.png")], in: tab.id)
        #expect(terminal.sendMessage())
        #expect(await eventually { terminal.sending == .sent(pressedReturn: false) })

        // The app is left, and what was not finished would be written.
        store.messages.write("later", with: [], in: tab.id)
        store.resignedActive()
        store.enteredBackground()
        terminal.disappeared(from: 1)
    }
}
