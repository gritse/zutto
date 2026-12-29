//
//  ChoosingARecentDirectoryTests.swift
//  ZuttoTests
//

import Testing
@testable import Zutto
@testable import ZuttoClient
@testable import ZuttoProtocol
@testable import ZuttoRelay
@testable import ZuttoRelayTestSupport

/// A workspace started in a directory the person chose, on the machine it is on, and a
/// directory that turns out to be gone.
struct ChoosingARecentDirectoryTests {
    private typealias M = ListedMachineSamples
    private typealias S = CatalogWindowSamples

    private static let home = "/Users/me"
    private static let api = RecentDirectory(machine: "Work", path: "/srv/api")
    private static let infra = RecentDirectory(path: "/Users/me/infra")
    private static let work = RecentDirectory(path: "/Users/me/work")

    /// This Mac's catalog and a Mac's in the list, with directories on both.
    private static func window() -> WorkspacesState {
        var state = M.both()

        workspacesReduce(state: &state, action: .recentDirectories(.loaded([work, infra, api], home: home)))

        return state
    }

    /// Where the sessions asked of a machine's agent are to start.
    private static func directories(_ effects: [WorkspacesEffect], on machine: CatalogMachine) -> [String] {
        S.sent(effects, to: machine).compactMap(\.directory)
    }

    private static func saved(_ effects: [WorkspacesEffect]) -> [RecentDirectory]? {
        for case .recentDirectories(.save(let directories)) in effects {
            return directories
        }

        return nil
    }

    /// Chooses "infra", and gives what the agent's look then found of its new session.
    private static func choose(_ directory: RecentDirectory, foundIn start: String?, on state: inout WorkspacesState) throws -> [WorkspacesEffect] {
        workspacesReduce(state: &state, action: .recentDirectories(.chosen(directory)))

        let tab = try #require(state.focusedTab)
        let session = try #require(state.workspaces[id: tab.workspace]?.tabs[id: tab]?.relay?.session?.name)
        let machine = directory.machine.map(CatalogMachine.machine) ?? .thisMac

        return workspacesReduce(state: &state, action: .catalog(.told(machine, .facts([session: CatalogFacts(directory: start)]))))
    }

    // MARK: Making the workspace

    @Test func aDirectoryOfThisMacStartsAWorkspaceHere() {
        var state = Self.window()
        let count = state.workspaces.count
        let effects = workspacesReduce(state: &state, action: .recentDirectories(.chosen(Self.infra)))

        #expect(Self.directories(effects, on: .thisMac) == [Self.infra.path])
        #expect(Self.directories(effects, on: M.mac).isEmpty)
        #expect(state.workspaces.count == count + 1)
        #expect(state.selectedWorkspace?.machine == nil)
        #expect(Self.saved(effects) == [Self.infra, Self.work, Self.api])
    }

    @Test func oneOfAMachineStartsItThere() {
        var state = Self.window()
        let effects = workspacesReduce(state: &state, action: .recentDirectories(.chosen(Self.api)))

        #expect(Self.directories(effects, on: M.mac) == [Self.api.path])
        #expect(Self.directories(effects, on: .thisMac).isEmpty)
        #expect(state.selectedWorkspace?.machine == "Work")
        #expect(Self.saved(effects) == [Self.api, Self.work, Self.infra])
    }

    /// It is listed, to be chosen again once the machine is reached.
    @Test func noWorkspaceIsMadeOnAMachineThatIsNotReached() {
        var state = Self.window()

        state.catalog.machines[M.mac]?.phase = .connecting

        let workspaces = state.workspaces
        let effects = workspacesReduce(state: &state, action: .recentDirectories(.chosen(Self.api)))

        #expect(state.workspaces == workspaces)
        #expect(Self.directories(effects, on: M.mac).isEmpty)
        #expect(Self.saved(effects) == [Self.api, Self.work, Self.infra])
        #expect(state.recentDirectories.awaited.isEmpty)
    }

    /// It moves up again after a whole stay, not after what was missing of one.
    @Test func theTimeSpentInAChosenDirectoryBeforeIsForgotten() {
        var recents = RecentDirectoriesState()

        recents.phase = .kept
        #expect(recents.follow(front: Self.infra) == [.count(Self.infra)])
        #expect(recents.noteChosen(Self.infra) == [.save([Self.infra]), .stopCounting, .forgetStay(in: Self.infra)])
        #expect(!recents.isCounting)
        #expect(recents.noteChosen(Self.work) == [.save([Self.work, Self.infra]), .forgetStay(in: Self.work)])
    }

    @Test func theOldViewStartsItsShellThereAndLooksForTheDirectory() {
        var state = WorkspacesState()

        state.config = .inAppView
        workspacesReduce(state: &state, action: .recentDirectories(.loaded([], home: Self.home)))

        let effects = workspacesReduce(state: &state, action: .recentDirectories(.chosen(Self.infra)))

        #expect(state.selectedWorkspace?.tabs.first?.directory == Self.infra.path)
        #expect(effects.contains(.recentDirectories(.lookFor(Self.infra))))
        #expect(state.recentDirectories.awaited.isEmpty)
        #expect(state.recentDirectories.entries == [Self.infra])

        workspacesReduce(state: &state, action: .recentDirectories(.notThere(Self.infra)))
        #expect(state.recentDirectories.entries.isEmpty)
    }

    /// A tab of the old view has the directory it was asked for though its shell started
    /// at home; one of a catalog has the one its agent found.
    @Test func aStayIsCheckedInTheOldViewAlone() {
        var old = WorkspacesState(workspaces: [.sample(id: 1, tabs: [1], selected: 1)], selection: 1)

        old.config = .inAppView
        old.workspaces[0].tabs[0].directory = Self.infra.path
        workspacesReduce(state: &old, action: .recentDirectories(.loaded([], home: Self.home)))

        let effects = workspacesReduce(state: &old, action: .recentDirectories(.stayed(Self.infra)))

        #expect(effects == [.recentDirectories(.save([Self.infra])), .recentDirectories(.lookFor(Self.infra))])

        var state = Self.window()

        workspacesReduce(state: &state, action: .recentDirectories(.cleared))
        workspacesReduce(state: &state, action: .tabs(.terminal(tabID(1, 1), .attached(title: nil, status: nil)), in: 1))
        #expect(state.recentDirectories.isCounting)
        #expect(workspacesReduce(state: &state, action: .recentDirectories(.stayed(Self.work))) == [.recentDirectories(.save([Self.work]))])
    }

    // MARK: A directory that is gone

    @Test func aShellThatStartsAtHomeInsteadDropsTheDirectory() throws {
        var state = Self.window()
        let effects = try Self.choose(Self.infra, foundIn: Self.home, on: &state)

        #expect(Self.saved(effects) == [Self.work, Self.api])
        #expect(state.recentDirectories.awaited.isEmpty)
    }

    @Test func soDoesOneOnAMachine() throws {
        var state = Self.window()
        let effects = try Self.choose(Self.api, foundIn: "/Users/other", on: &state)

        #expect(Self.saved(effects) == [Self.work, Self.infra])
    }

    @Test func aShellThatStartsThereKeepsItAndGoingHomeLaterChangesNothing() throws {
        var state = Self.window()
        let effects = try Self.choose(Self.infra, foundIn: Self.infra.path, on: &state)

        #expect(Self.saved(effects) == nil)

        let tab = try #require(state.focusedTab)
        let session = try #require(state.workspaces[id: tab.workspace]?.tabs[id: tab]?.relay?.session?.name)

        workspacesReduce(state: &state, action: .catalog(.told(.thisMac, .facts([session: CatalogFacts(directory: Self.home)]))))
        #expect(state.recentDirectories.entries.first == Self.infra)
    }

    /// The system tells a path with its links followed.
    @Test func aPathThatReadsOtherwiseOnceAShellIsThereIsNotGone() throws {
        var state = Self.window()
        let linked = RecentDirectory(path: "/tmp/build")
        let effects = try Self.choose(linked, foundIn: "/private/tmp/build", on: &state)

        #expect(Self.saved(effects) == nil)
        #expect(state.recentDirectories.entries.first == linked)
    }

    @Test func aLookThatFoundNoDirectoryIsNoAnswerYet() throws {
        var state = Self.window()
        let effects = try Self.choose(Self.infra, foundIn: nil, on: &state)

        #expect(Self.saved(effects) == nil)
        #expect(state.recentDirectories.awaited.count == 1)
    }

    @Test func aTabThatWentIsWaitedForNoLonger() throws {
        var state = Self.window()

        workspacesReduce(state: &state, action: .recentDirectories(.chosen(Self.infra)))

        let tab = try #require(state.focusedTab)

        state.workspaces.removeAll { $0.id == tab.workspace }
        workspacesReduce(state: &state, action: .windowKeyChanged(isKey: true))

        #expect(state.recentDirectories.awaited.isEmpty)
        #expect(state.recentDirectories.entries.first == Self.infra)
    }

    // MARK: The panel

    @Test func thePanelOpensAndCloses() {
        var recents = RecentDirectoriesState()

        expect(.chooseRequested, on: &recents) { $0.isChoosing = true }
        expect(.chooserClosed, on: &recents) { $0.isChoosing = false }
        expect(.picked(path: "/tmp/build/"), on: &recents, effects: [.resolve(path: "/tmp/build/")])
        expect(.chosen(Self.infra), on: &recents, chosen: Self.infra)
    }

    @Test func theHomeFolderStartsAWorkspaceAndIsNotListed() {
        var state = Self.window()
        let effects = workspacesReduce(state: &state, action: .recentDirectories(.chosen(RecentDirectory(path: Self.home))))

        #expect(Self.directories(effects, on: .thisMac) == [Self.home])
        #expect(state.recentDirectories.entries == [Self.work, Self.infra, Self.api])
        #expect(state.recentDirectories.awaited.isEmpty)
    }

    /// Each on its own: another sheet or alert of the window, and this Mac's agent away.
    @Test func thePanelIsNotOpenedBehindAnythingElseNorForNothing() {
        let others: [(inout WorkspacesState) -> Void] = [
            { $0.recentDirectories.isChoosing = true },
            { $0.newFolderPrompt = NewFolderPrompt(section: .thisMac, workspace: nil) },
            { $0.ghosttyImport = .offered },
            { $0.claudeSkill = .claudeMissing },
            { $0.configOpenFailure = "no editor" },
            { $0.remotes.writeFailure = "no space" },
            { $0.catalog.machines[.thisMac]?.phase = .connecting },
        ]

        #expect(Self.window().canChooseDirectory)

        for other in others {
            var state = Self.window()

            other(&state)
            #expect(!state.canChooseDirectory)

            let before = state

            #expect(workspacesReduce(state: &state, action: .recentDirectories(.chooseRequested)).isEmpty)
            #expect(state == before)
        }
    }

    @Test func aNewFoldersNameWaitsForThePanelWhichGivesTheKeyboardBack() throws {
        var state = Self.window()

        workspacesReduce(state: &state, action: .recentDirectories(.chooseRequested))
        #expect(state.recentDirectories.isChoosing)
        #expect(!AppCommand.newFolder.isEnabled(in: state))

        workspacesReduce(state: &state, action: .machine(.thisMac, .newFolderRequested))
        #expect(state.newFolderPrompt == nil)

        let effects = workspacesReduce(state: &state, action: .recentDirectories(.chooserClosed))
        let tab = try #require(state.focusedTab)

        #expect(effects.contains(.tabs(.focusTerminal(tab))))
        #expect(AppCommand.newFolder.isEnabled(in: state))
    }

    // MARK: Clear Menu

    @Test func aClearedListStaysEmptyUntilThePersonLeavesAndComesBack() {
        var state = Self.window()

        workspacesReduce(state: &state, action: .tabs(.terminal(tabID(1, 1), .attached(title: nil, status: nil)), in: 1))
        workspacesReduce(state: &state, action: .catalog(.told(.thisMac, .facts([CatalogSamples.sessionID: CatalogFacts(directory: Self.infra.path)]))))
        #expect(state.recentDirectories.isCounting)

        let effects = workspacesReduce(state: &state, action: .recentDirectories(.cleared))

        #expect(effects == [.recentDirectories(.stopCounting), .recentDirectories(.forgetStays), .recentDirectories(.save([]))])
        #expect(!state.recentDirectories.isCounting)

        #expect(workspacesReduce(state: &state, action: .windowActivityChanged(isActive: true)).contains(.recentDirectories(.count(Self.infra))) == false)
        workspacesReduce(state: &state, action: .windowKeyChanged(isKey: false))
        #expect(workspacesReduce(state: &state, action: .windowKeyChanged(isKey: true)).contains(.recentDirectories(.count(Self.infra))))
    }
}
