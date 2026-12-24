//
//  IsolationTests.swift
//  ZuttoEngineTests
//

import Foundation
import Testing
import ZuttoEngine

/// Every value of the interface is used here away from the main actor, also the types
/// that stand inside a `nonisolated` one without saying it themselves. It is the compiler that tests:
/// what belonged to the main actor would not compile in these functions. The import is
/// a plain one, as an app's: what is not public does not compile here either.
struct IsolationTests {
    nonisolated static func values() -> [any Sendable] {
        let machine = Machine.ID(rawValue: "5B1D2C3E-4F5A-4B6C-8D7E-9F0A1B2C3D4E")
        let trouble = Trouble(.loginRefused, at: .login)
        let question = HostKeyQuestion(machine: machine, shown: HostKey(kind: "ED25519", fingerprint: "SHA256:x"), command: "ssh-keygen")
        var draft = MachineDraft()

        draft.port = "x"
        draft.system = .mac

        let fields: Set<MachineDraft.Field> = [.name, .host, .port, .user]
        let problem = MachineDraft.Problem.notAPort

        _ = String(localized: trouble.explanation)
        _ = problem.explanation.map { String(localized: $0) }
        _ = Trouble.Kind.allCases.map(\.rawValue)
        _ = ConnectionStage.allCases.sorted()
        _ = MachineSystem.allCases
        _ = question.id == question
        _ = question.shown.kind + question.shown.fingerprint + question.command
        _ = fields.contains(.port)
        _ = trouble.remedy == .showPhoneKey
        _ = trouble.kind == .loginRefused && trouble.stage == .login

        return [machine, trouble, question, draft, problem,
                Storage.ready, Storage.notSaved, Storage.unreadable(isFromANewerApp: true),
                PhoneKey.making, PhoneKey.ready(line: "x"), PhoneKey.unusable,
                Standing.connecting(.reaching), Standing.connected, Standing.updating, Standing.troubled(trouble),
                Remedy.tryAgain, Remedy.openSettings, Remedy.editMachine, Remedy.compareHostKey, Remedy.showPhoneKey]
    }

    @Test func theValuesAreMadeAwayFromTheMainActor() async {
        let count = await Task.detached { Self.values().count }.value

        #expect(count == 20)
    }

    @Test func anIdIsATextForANavigationPathAndWhatASceneKeeps() throws {
        let id = Machine.ID(rawValue: "5B1D2C3E-4F5A-4B6C-8D7E-9F0A1B2C3D4E")
        let written = try JSONEncoder().encode([id])

        #expect(String(decoding: written, as: UTF8.self) == #"["5B1D2C3E-4F5A-4B6C-8D7E-9F0A1B2C3D4E"]"#)
        #expect(try JSONDecoder().decode([Machine.ID].self, from: written) == [id])
        #expect(Machine.ID(rawValue: id.rawValue) == id)
    }
}
