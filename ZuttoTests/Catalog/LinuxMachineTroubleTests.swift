//
//  LinuxMachineTroubleTests.swift
//  ZuttoTests
//

import Foundation
import Testing
@testable import Zutto
@testable import ZuttoClient
@testable import ZuttoRelay

/// What keeps a Linux machine's agent, `zutto-session` reached through `ssh`, as the
/// header and the note say it: a program not found or too old, with the page of the
/// release to take it from, which nothing tries again by itself, and an agent that
/// could not be started, with what it said.
struct LinuxMachineTroubleTests {
    @Test(arguments: [
        (RemoteEnding.exited(127), CatalogTrouble.programNotFound),
        (.exited(126), .programNotFound),
        (.exited(64), .tooOld),
        (.exited(69), .agentNotStarted(said: "no catalog")),
        (.exited(255), .notReached("zutto-session: its agent could not be started: no catalog")),
    ])
    func linksEndSaysWhatKeptTheAgent(ending: RemoteEnding, trouble: CatalogTrouble) {
        let said = "zutto-session: its agent could not be started: no catalog\n"

        #expect(RemoteAgentChannel.trouble(of: ending, said: said, on: .linux) == trouble)
    }

    /// A program built for another kind of processor, which the machine's shell read
    /// as a script and could not (2), is one that cannot be run, which nothing tries
    /// again by itself; a 2 that says nothing of it is the link's.
    @Test func programOfAnotherProcessorIsOneThatCannotBeRun() {
        let said = "sh: /home/claude/.local/bin/zutto-session: line 1: syntax error: unexpected \"(\"\n"

        #expect(RemoteAgentChannel.trouble(of: .exited(2), said: said, on: .linux) == .programNotFound)
        #expect(RemoteAgentChannel.trouble(of: .exited(2), said: "", on: .linux) == .linkFailed(status: 2, said: ""))
        #expect(CatalogRetry(after: .programNotFound, on: .machine("Playground")) == .never)
    }

    /// Why the agent could not be started is said once: what `connect` said, without
    /// its name and its own words for it.
    @Test func agentNotStartedSaysWhyOnce() {
        let said = "zutto-session: \(AgentStart.notStarted): the catalog's folder /home/me/.local/share/zutto/catalog/x cannot be made: Permission denied\n"
        let trouble = RemoteAgentChannel.trouble(of: .exited(69), said: said, on: .linux)

        #expect(trouble == .agentNotStarted(said: "the catalog's folder /home/me/.local/share/zutto/catalog/x cannot be made: Permission denied"))
        #expect(MachineStatus.agentUnreachable(trouble ?? .noAnswer).problem(of: "Box") == "The agent on Box could not be reached: it could not be started (the catalog's folder /home/me/.local/share/zutto/catalog/x cannot be made: Permission denied).")
        #expect(RemoteAgentChannel.trouble(of: .exited(69), said: "zutto-session: its agent is not running: nobody listens on /tmp/a\n", on: .linux) == .agentNotStarted(said: "its agent is not running: nobody listens on /tmp/a"))
    }

    /// A Mac's link says the same statuses as before.
    @Test func macsLinkIsReadAsBefore() {
        #expect(RemoteAgentChannel.trouble(of: .exited(127), said: "", on: .mac) == .notInstalled)
        #expect(RemoteAgentChannel.trouble(of: .exited(69), said: "", on: .mac) == .agentNotRunning)
        #expect(RemoteAgentChannel.trouble(of: .exited(64), said: "", on: .mac) == .linkFailed(status: 64, said: ""))
    }

    /// Only the person can install or update the program there.
    @Test func programNotFoundOrTooOldIsNeverTriedAgainByItself() {
        #expect(CatalogRetry(after: .programNotFound, on: .machine("Playground")) == .never)
        #expect(CatalogRetry(after: .tooOld, on: .machine("Playground")) == .never)
        #expect(CatalogRetry(after: .agentNotStarted(said: ""), on: .machine("Playground")) == .growing)
    }

    @Test func machineWithAProgramNotFoundOrTooOldWasReached() {
        #expect(CatalogTrouble.programNotFound.saysTheMachineIsReached)
        #expect(CatalogTrouble.tooOld.saysTheMachineIsReached)
        #expect(CatalogTrouble.agentNotStarted(said: "").saysTheMachineIsReached)
    }

    @Test func wordingNamesTheReleasePage() {
        let page = ReleasePage.ofThisApp.url

        #expect(CatalogTrouble.programNotFound.reason.contains("zutto-session was not found there, or cannot be run (the build for another kind of processor?)"))
        #expect(CatalogTrouble.programNotFound.reason.contains(page))
        #expect(CatalogTrouble.programNotFound.reason.contains("choose Mac for it in Settings ▸ Machines"))
        #expect(CatalogTrouble.tooOld.reason.contains("older than this Zutto needs"))
        #expect(CatalogTrouble.tooOld.reason.contains(page))
        #expect(CatalogTrouble.agentNotStarted(said: "no catalog").reason == "it could not be started (no catalog)")
    }

    /// The note shows the page as a link.
    @Test func noteLinksTheReleasePage() throws {
        let note = WorkspaceNote.notTried(machine: "Playground", .agentUnreachable(.tooOld))
        let page = ReleasePage.ofThisApp.url
        let range = try #require(note.linkedText.range(of: page))

        #expect(note.linkedText[range].link == URL(string: page))
    }

    @Test(arguments: [
        ("0.1.4" as String?, SessionBuild.release, "https://github.com/gritse/zutto/releases/tag/v0.1.4"),
        ("0.1.4", .debug, "https://github.com/gritse/zutto/releases"),
        (nil, .release, "https://github.com/gritse/zutto/releases"),
        ("", .release, "https://github.com/gritse/zutto/releases"),
    ])
    func releasePageIsThisVersionsForAReleaseBuild(version: String?, build: SessionBuild, url: String) {
        #expect(ReleasePage(version: version, build: build).url == url)
    }

    @Test func tabThatCannotAttachSaysWhatTheMachinesKindNeeds() {
        #expect(SessionLoss.couldNotReach(.agentMissing(.linux)).message(onThisMac: false).contains("zutto-session was not found on the machine, or cannot be run there"))
        #expect(SessionLoss.couldNotReach(.agentTooOld(.linux)).message(onThisMac: false).contains(ReleasePage.ofThisApp.url))
        #expect(SessionLoss.couldNotReach(.agentMissing(.mac)).message(onThisMac: false).contains("Zutto was not found on the Mac"))
    }
}
