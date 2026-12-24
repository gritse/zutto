//
//  CatalogSettingsTests.swift
//  ZuttoTests
//

import Foundation
import Testing
@testable import ZuttoAgent
@testable import ZuttoAgentTestSupport
@testable import ZuttoRelay
@testable import ZuttoRelayTestSupport

/// The settings of the Zutto on the Mac, kept by its agent in `settings.json` beside
/// the catalog (`CatalogKeeper+Settings`), served in the test's own process.
@Suite(.serialized)
@MainActor
struct CatalogSettingsTests {
    /// The settings are read by the next agent; a setting left out is kept, and one
    /// never told is on.
    @Test func theSettingsAreKeptForTheNextAgent() async throws {
        let folder = try TemporaryFolder()
        let first = try ServedCatalog(in: folder)
        let peer = try await first.peer()

        #expect(first.catalog.keeper.settings.resumesClaude)
        #expect(await peer.ask(.settings(id: 1, CatalogSettings(resumeClaude: false)))?.status == SessionExitStatus.done)
        #expect(await peer.ask(.settings(id: 2, CatalogSettings()))?.status == SessionExitStatus.done)

        await first.end()

        let next = try ServedCatalog(in: folder)

        #expect(next.catalog.keeper.settings == CatalogSettings(resumeClaude: false))
        #expect(Self.text(at: next.place.settings) == #"{"resume_claude":false}"#)

        await next.end()
    }

    /// What is told is put into the file as it is: a setting this agent does not
    /// know, which a newer one wrote, stays; a file that cannot be read counts as
    /// never told, and is written anew at the next tell.
    @Test func aTellKeepsWhatThisAgentDoesNotKnow() async throws {
        let folder = try TemporaryFolder()
        let place = CatalogPlace(folder: folder.url.path + "/c")

        try FileManager.default.createDirectory(atPath: place.folder, withIntermediateDirectories: true)
        try Data(#"{"later":7,"resume_claude":true}"#.utf8).write(to: URL(fileURLWithPath: place.settings))

        let served = try ServedCatalog(in: folder)
        let peer = try await served.peer()

        _ = await peer.ask(.settings(id: 1, CatalogSettings(resumeClaude: false)))

        #expect(Self.text(at: place.settings) == #"{"later":7,"resume_claude":false}"#)

        try Data("not json".utf8).write(to: URL(fileURLWithPath: place.settings))
        await served.end()

        let next = try ServedCatalog(in: folder)
        let again = try await next.peer()

        #expect(next.catalog.keeper.settings.resumesClaude)

        _ = await again.ask(.settings(id: 1, CatalogSettings(resumeClaude: false)))

        #expect(Self.text(at: place.settings) == #"{"resume_claude":false}"#)

        await next.end()
    }

    /// Whether shells are started with the script that names their tabs is kept as
    /// the word that was told, beside the other settings: never told is yes, `none`
    /// is no, and a word this agent does not know is yes. A tell of something else
    /// leaves it as it was.
    @Test func theShellIntegrationSettingIsKeptAsTheWordThatWasTold() async throws {
        let folder = try TemporaryFolder()
        let first = try ServedCatalog(in: folder)
        let peer = try await first.peer()

        #expect(first.catalog.keeper.settings.integratesShells)
        #expect(first.catalog.keeper.shellIntegrationFolder == first.place.folder + "/shell-integration")

        #expect(await peer.ask(.settings(id: 1, CatalogSettings(resumeClaude: false)))?.status == SessionExitStatus.done)
        #expect(await peer.ask(.settings(id: 2, CatalogSettings(shellIntegration: "none")))?.status == SessionExitStatus.done)

        #expect(Self.text(at: first.place.settings) == #"{"resume_claude":false,"shell_integration":"none"}"#)
        #expect(!first.catalog.keeper.settings.integratesShells)
        #expect(first.catalog.keeper.shellIntegrationFolder == nil)

        #expect(await peer.ask(.settings(id: 3, CatalogSettings(resumeClaude: true, colors: .sample)))?.status == SessionExitStatus.done)

        #expect(Self.text(at: first.place.settings) == #"{"resume_claude":true,"shell_integration":"none"}"#)

        await first.end()

        let next = try ServedCatalog(in: folder)
        let again = try await next.peer()

        #expect(next.catalog.keeper.settings.shellIntegration == "none")
        #expect(next.catalog.keeper.shellIntegrationFolder == nil)

        #expect(await again.ask(.settings(id: 1, CatalogSettings(shellIntegration: "zsh")))?.status == SessionExitStatus.done)

        #expect(next.catalog.keeper.settings.integratesShells)
        #expect(Self.text(at: next.place.settings) == #"{"resume_claude":true,"shell_integration":"zsh"}"#)

        #expect(await again.ask(.settings(id: 2, CatalogSettings(shellIntegration: "detect")))?.status == SessionExitStatus.done)

        #expect(next.catalog.keeper.shellIntegrationFolder == next.place.shellIntegration)

        await next.end()
    }

    /// The colors in effect go to the holders at every tell, also the same ones
    /// again, as a holder takes only other ones, and are kept in a file of their own,
    /// not in the settings' file: the next agent hands them to its holders at its
    /// start. Colors that a session would not take are dropped, and a tell without
    /// colors leaves them as they were.
    @Test func theColorsGoToTheHoldersAndAreKeptInAFileOfTheirOwn() async throws {
        let folder = try TemporaryFolder()
        let served = try ServedCatalog(in: folder)
        let holding = try #require(served.fakeHolding)
        let peer = try await served.peer()
        var unfit = WindowColors.sample

        unfit.palette.removeLast()

        #expect(await peer.ask(.settings(id: 1, CatalogSettings(resumeClaude: false, colors: .sample)))?.status == SessionExitStatus.done)
        #expect(await peer.ask(.settings(id: 2, CatalogSettings(colors: .sample)))?.status == SessionExitStatus.done)
        #expect(await peer.ask(.settings(id: 3, CatalogSettings(resumeClaude: false)))?.status == SessionExitStatus.done)
        #expect(await peer.ask(.settings(id: 4, CatalogSettings(colors: unfit)))?.status == SessionExitStatus.done)
        #expect(await peer.ask(.settings(id: 5, CatalogSettings(colors: .lightSample)))?.status == SessionExitStatus.done)

        #expect(holding.restyles == [.sample, .sample, .lightSample])
        #expect(served.catalog.keeper.settings == CatalogSettings(resumeClaude: false, colors: .lightSample))
        #expect(Self.text(at: served.place.settings) == #"{"resume_claude":false}"#)

        await served.end()

        let next = try ServedCatalog(in: folder)
        let nextHolding = try #require(next.fakeHolding)

        #expect(nextHolding.restyles == [.lightSample])
        #expect(next.catalog.keeper.settings.colors == .lightSample)

        await next.end()
    }

    /// The programs that come back with their tabs are kept as the names they can
    /// be, in the settings' file, and read by the next agent, which keeps of a file
    /// somebody edited what it keeps of a tell.
    @Test func theProgramsAreKeptForTheNextAgent() async throws {
        let folder = try TemporaryFolder()
        let first = try ServedCatalog(in: folder)
        let peer = try await first.peer()

        #expect(first.catalog.keeper.settings.restoredPrograms == [])
        #expect(await peer.ask(.settings(id: 1, CatalogSettings(restorePrograms: ["lazygit", "/bin/sh", "claude", "btop", "lazygit"])))?.status == SessionExitStatus.done)

        #expect(first.catalog.keeper.settings.restoredPrograms == ["lazygit", "btop"])
        #expect(Self.text(at: first.place.settings) == #"{"restore_programs":["lazygit","btop"]}"#)

        await first.end()

        let next = try ServedCatalog(in: folder)

        #expect(next.catalog.keeper.settings == CatalogSettings(restorePrograms: ["lazygit", "btop"]))

        await next.end()

        try Data(#"{"restore_programs":["htop","a b","claude"],"resume_claude":false}"#.utf8).write(to: URL(fileURLWithPath: next.place.settings))

        let later = try ServedCatalog(in: folder)

        #expect(later.catalog.keeper.settings == CatalogSettings(resumeClaude: false, restorePrograms: ["htop"]))

        await later.end()
    }

    /// A tell that says nothing of the programs, as one of the colors alone or of
    /// another setting, leaves the list as it was, in memory and in the file.
    @Test func aTellWithoutProgramsLeavesThem() async throws {
        let served = try ServedCatalog()
        let peer = try await served.peer()

        _ = await peer.ask(.settings(id: 1, CatalogSettings(restorePrograms: ["lazygit"])))

        #expect(await peer.ask(.settings(id: 2, CatalogSettings(colors: .sample)))?.status == SessionExitStatus.done)
        #expect(await peer.ask(.settings(id: 3, CatalogSettings(resumeClaude: false, shellIntegration: "none")))?.status == SessionExitStatus.done)
        #expect(await peer.ask(.settings(id: 4, CatalogSettings()))?.status == SessionExitStatus.done)

        #expect(served.catalog.keeper.settings.restoredPrograms == ["lazygit"])
        #expect(Self.text(at: served.place.settings) == #"{"restore_programs":["lazygit"],"resume_claude":false,"shell_integration":"none"}"#)

        await served.end()
    }

    /// An empty list is told as one, and takes the programs away; a tell of another
    /// setting alone does not bring them back.
    @Test func anEmptyListTakesThemAway() async throws {
        let folder = try TemporaryFolder()
        let served = try ServedCatalog(in: folder)
        let peer = try await served.peer()

        _ = await peer.ask(.settings(id: 1, CatalogSettings(resumeClaude: true, restorePrograms: ["lazygit", "btop"])))

        #expect(await peer.ask(.settings(id: 2, CatalogSettings(restorePrograms: [])))?.status == SessionExitStatus.done)

        #expect(served.catalog.keeper.settings.restoredPrograms == [])
        #expect(Self.text(at: served.place.settings) == #"{"restore_programs":[],"resume_claude":true}"#)

        await served.end()

        let next = try ServedCatalog(in: folder)

        #expect(next.catalog.keeper.settings.restorePrograms == [])

        await next.end()
    }

    private static func text(at path: String) -> String? {
        FileManager.default.contents(atPath: path).map { String(decoding: $0, as: UTF8.self) }
    }
}
