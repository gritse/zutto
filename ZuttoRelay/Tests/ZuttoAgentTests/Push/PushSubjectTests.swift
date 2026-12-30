//
//  PushSubjectTests.swift
//  ZuttoAgentTests
//

import Testing
@testable import ZuttoAgent
@testable import ZuttoPush
@testable import ZuttoRelay

/// What a message calls the tab it is about, and where that is.
struct PushSubjectTests {
    private static func subject(
        name: String? = nil,
        title: String? = nil,
        directory: String? = nil,
        workspace: String? = nil
    ) -> PushSubject {
        PushSubject(
            catalog: "C",
            session: CatalogSession(id: "S", socket: "/t/s", workspace: "W", name: name, directory: directory),
            workspace: CatalogWorkspace(id: "W", number: 3, name: workspace),
            title: title,
            app: "claude"
        )
    }

    @Test func tabIsItsNameElseItsTitleElseItsFolder() {
        #expect(Self.subject(name: "build", title: "vim", directory: "/srv").tab == "build")
        #expect(Self.subject(name: " ", title: "vim", directory: "/srv").tab == "vim")
        #expect(Self.subject(title: "", directory: "/srv/web").tab == "/srv/web")
        #expect(Self.subject().tab == nil)
    }

    /// The beginning of a long path is the part that says least.
    @Test func longFolderIsItsOwnName() {
        #expect(Self.subject(directory: "/" + String(repeating: "a/", count: 80) + "web").tab == "web")
    }

    @Test func textsAreBoundedAndOneLine() throws {
        let tab = try #require(Self.subject(name: "a\nb" + String(repeating: "\u{E9}", count: 200)).tab)

        #expect(tab.utf8.count <= PushContent.textBytes)
        #expect(tab.hasPrefix("ab\u{E9}"))
    }

    /// "Workspace 3" says nothing on a phone.
    @Test func workspaceIsSaidOnlyWhenThePersonNamedIt() {
        #expect(Self.subject(workspace: "Web").workspaceName == "Web")
        #expect(Self.subject().workspaceName == nil)
        #expect(Self.subject(workspace: "  ").workspaceName == nil)
    }

    /// The fullest one still fits the one length every message has.
    @Test func fullestMessageFits() throws {
        let bench = PushPhoneBench()
        let long = String(repeating: "\"", count: 400)
        let need = PushNeed(session: String(repeating: "S", count: 36), record: long, state: .blocked, began: .max)
        let subject = PushSubject(
            catalog: String(repeating: "C", count: 36),
            session: CatalogSession(id: need.session, socket: "/t/s", workspace: "W", name: long),
            workspace: CatalogWorkspace(id: String(repeating: "W", count: 36), number: 3, name: long),
            title: nil,
            app: String(repeating: "a", count: CatalogLimits.statusAppBytes)
        )
        let content = PushContent(need, about: subject, secret: bench.keys.secret, at: .max, waiting: .max)

        #expect(try content.sealed(for: bench.keys.recipient).count == 2_162)
    }
}
