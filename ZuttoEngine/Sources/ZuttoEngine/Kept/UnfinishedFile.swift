//
//  UnfinishedFile.swift
//  ZuttoEngine
//

internal import Foundation

/// `unfinished.json`: what the person wrote and did not send, or did not finish sending, and
/// the form of a machine that was not added yet.
///
/// **It grows by three rules.** A new field is an optional, or the file of the app before is taken
/// for a broken one and the person's text is set aside. The number goes up only when an app from
/// before must not read it. `state` and `system` may get new words, which every app reads.
///
///     {"format":1,"messages":[{"catalog":"…","files":[{"id":"…","name":"a.png"}],"id":"…","machine":"…","session":"…","state":"written","text":"…"}],
///      "newMachine":{"host":"workshop.example","name":"","port":"22","system":"mac","user":"me"}}
nonisolated struct UnfinishedFile: Codable, Equatable, Sendable {
    var format = KeptFormat.current
    var messages: [Entry] = []
    var newMachine: Form?

    struct Entry: Codable, Equatable, Sendable {
        var id: UUID
        var machine: String
        var session: String

        /// The id of the catalog the tab was in, when it was known.
        var catalog: String?

        var text: String
        var files: [File]

        /// `written`, or a word that says that it may have arrived: `sending`, `inDoubt`.
        var state: String

        var tab: WorkspaceTab.ID {
            WorkspaceTab.ID(machine: Machine.ID(rawValue: machine), session: session)
        }
    }

    struct File: Codable, Equatable, Sendable {
        var id: UUID
        var name: String
    }

    struct Form: Codable, Equatable, Sendable {
        var name: String
        var host: String
        var port: String
        var user: String
        var system: String
    }

    init() {}

    init(messages: [Message], catalogs: [WorkspaceTab.ID: String] = [:], newMachine draft: MachineDraft?) {
        self.messages = messages.map { message in
            Entry(
                id: message.id,
                machine: message.tab.machine.rawValue,
                session: message.tab.id.inCatalog,
                catalog: catalogs[message.tab],
                text: message.text,
                files: message.files.map { File(id: $0.id, name: $0.name) },
                state: Self.word(for: message)
            )
        }

        newMachine = draft.map { draft in
            Form(name: draft.name, host: draft.host, port: draft.port, user: draft.user, system: MachinesFile.word(for: draft.system))
        }
    }

    /// How far a message is, in the file, for good. One that came back and may have arrived is
    /// still in doubt.
    private static func word(for message: Message) -> String {
        switch message.state {
        case .written: message.mayHaveArrived ? "inDoubt" : "written"
        case .sending: "sending"
        case .sent, .inDoubt: "inDoubt"
        }
    }

    /// The catalog of each message's tab.
    var catalogs: [WorkspaceTab.ID: String] {
        messages.reduce(into: [:]) { $0[$1.tab] = $1.catalog ?? $0[$1.tab] }
    }

    /// The messages, as a run begins with them. One that was being sent as the app ended may
    /// have arrived, whole or in part. So may one whose file is gone, as a file goes only with
    /// a message that was dealt with, and every one of a file that is behind. A word this app does
    /// not know is read as `written`.
    func messages(with files: MessageFiles, isBehind: Bool = false) -> [Message] {
        messages.map { entry in
            let there = entry.files.map { files.attachment($0.id, name: $0.name) }.filter(files.has)
            let mayHaveArrived = isBehind || there.count < entry.files.count || ["sending", "inDoubt"].contains(entry.state)

            return Message(
                id: entry.id,
                tab: entry.tab,
                text: entry.text,
                files: there,
                state: mayHaveArrived ? .inDoubt : .written
            )
        }
        .filter { !$0.isEmpty }
    }

    var draft: MachineDraft? {
        newMachine.map { form in
            var draft = MachineDraft()

            draft.name = form.name
            draft.host = form.host
            draft.port = form.port
            draft.user = form.user
            draft.system = MachineSystem.allCases.first { MachinesFile.word(for: $0) == form.system } ?? draft.system

            return draft
        }
    }

    /// Whether a message that another one of these has as written was sent since.
    func hasMovedOn(from before: UnfinishedFile) -> Bool {
        let written = Set(messages.filter { $0.state == "written" }.map(\.id))

        return before.messages.contains { $0.state == "written" && !written.contains($0.id) }
    }

    /// The same without what is typed letter by letter: where two differ in this, something
    /// began, ended or moved on.
    var withoutWords: UnfinishedFile {
        var file = self

        for index in file.messages.indices {
            file.messages[index].text = ""
        }

        if let form = file.newMachine {
            file.newMachine = Form(name: "", host: "", port: "", user: "", system: form.system)
        }

        return file
    }
}
