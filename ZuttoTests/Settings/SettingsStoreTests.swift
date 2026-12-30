//
//  SettingsStoreTests.swift
//  ZuttoTests
//

import CoreGraphics
import Foundation
import Testing
@testable import Zutto
@testable import ZuttoRelayTestSupport

/// Changing settings through the window's store, down to a config file in a temporary
/// folder: what the file says afterwards, and that the terminals are styled once.
@MainActor
final class SettingsStoreTests {
    private static let start = "background-sessions = false\nfont-size = 14\n"

    private let folder: TemporaryFolder
    private let sessions = FakeTerminalSessions()
    private let sounds = FakeSoundPlayer()
    private let store: WorkspacesStore

    private var config: URL { folder.url.appending(path: "config") }

    init() throws {
        folder = try TemporaryFolder()

        try Data(Self.start.utf8).write(to: folder.url.appending(path: "config"))

        store = WorkspacesStore(
            sessions: sessions,
            configLoader: FileConfigLoader(directory: folder.url),
            layoutStore: InMemoryLayoutStore(),
            layoutSaves: FakeLayoutSaveSchedule(),
            recentDirectories: InMemoryRecentDirectoriesStore(),
            presence: FakeUserPresence(),
            sounds: sounds,
            closeQuestions: FakeCloseQuestions(),
            app: FakeAppTermination(),
            ghosttyImporter: FakeGhosttyConfigImporter(),
            claudeSkillInstaller: FakeClaudeSkillInstaller(),
            zuttoHome: nil,
            claudeSessions: FakeClaudeSessionListing(),
            remoteMachinesLoader: FakeRemoteMachinesLoader(),
            remoteConnections: FakeRemoteConnections(),
            daemon: FakeDaemonWatcher(),
            daemonCleanup: FakeDaemonCleanup(),
            agent: FakeAgentChannel(),
            remoteAgents: { _ in FakeAgentChannel() },
            updates: FakeAppUpdates(),
            searchDelay: nil,
            settingsPause: .seconds(3600),
            systemChoices: SystemChoices(fontFamilies: { [] }, soundNames: { [] })
        )

        store.appear()
    }

    private func text() throws -> String {
        try String(contentsOf: config, encoding: .utf8)
    }

    /// How often the terminals were styled.
    private var applied: Int {
        sessions.calls.count { call in
            if case .apply = call { true } else { false }
        }
    }

    @Test func boxAndMenuWriteTheirLineAndCountAtOnce() throws {
        let before = applied

        store[setting: "tab-numbering", on: "true", off: "false"] = true

        #expect(try text() == Self.start + "tab-numbering = true\n")
        #expect(store.config.numbersTabs)
        #expect(applied == before + 1)

        store[settingChoice: "window-show-tab-bar"] = "never"

        #expect(store.config.tabBarVisibility == .never)
        #expect(applied == before + 2)
    }

    /// As a number field does when it loses the keyboard.
    @Test func valueThatIsShownAlreadyIsNotWritten() throws {
        store[settingNumber: "window-padding-x", in: 0...100] = 10
        store[settingNumber: "font-size", in: 1...300] = 14
        store[settingChoice: "window-title"] = "tab"
        store[setting: "tab-numbering", on: "true", off: "false"] = false
        store.settingsGiveWindowSize = false
        store.settingsScrollMultiplier = ScrollMultiplier()

        #expect(try text() == Self.start)
    }

    @Test func stepsAreShownAtOnceAndWrittenOnceTheWindowLosesTheKeyboard() throws {
        let before = applied

        for size in 15...20 {
            store[steppedSetting: "font-size", in: 1...300] = Double(size)
        }

        #expect(store[settingNumber: "font-size", in: 1...300] == 20)
        #expect(try text() == Self.start)
        #expect(applied == before)

        store.send(.settings(.windowKeyChanged(isKey: false)))

        #expect(try text() == "background-sessions = false\nfont-size = 20\n")
        #expect(store.config.number("font-size") == 20)
        #expect(applied == before + 1)
    }

    @Test func quittingWritesTheStepsAndStylesNothingAnyMore() throws {
        store[steppedSetting: "font-size", in: 1...300] = 15

        let before = applied

        store.send(.appWillQuit)

        #expect(try text() == "background-sessions = false\nfont-size = 15\n")
        #expect(applied == before)
    }

    @Test func windowSizeIsWrittenAndTakenOutAsOne() throws {
        store.settingsGiveWindowSize = true
        store[settingWindowSize: .columns] = 120.4

        #expect(try text() == Self.start + "window-width = 120\nwindow-height = 24\n")

        store.settingsGiveWindowSize = false

        #expect(try text() == Self.start)
    }

    @Test func scrollSpeedsAreOneLine() throws {
        store.settingsScrollMultiplier.precision = 2
        store.settingsScrollMultiplier.discrete = -1

        #expect(try text() == Self.start + "mouse-scroll-multiplier = precision:2,discrete:0.01\n")
    }

    @Test func whatAnEditorSavedMeanwhileStaysAndIsReadWithTheChange() throws {
        let saved = "background-sessions = false\n# new\nfont-size = 30\nwindow-title = workspace\n"

        try Data(saved.utf8).write(to: config)

        store[setting: "tab-numbering", on: "true", off: "false"] = true

        #expect(try text() == saved + "tab-numbering = true\n")
        #expect(store.config.windowTitle == .workspace)
    }

    @Test func failedWriteIsSaidAndTheFilesValueShownAgain() throws {
        try FileManager.default.setAttributes([.posixPermissions: 0o400], ofItemAtPath: config.path)

        let before = applied

        store[steppedSetting: "font-size", in: 1...300] = 20
        store.send(.settings(.pauseEnded))

        #expect(store.settingsFailure != nil)
        #expect(store[settingNumber: "font-size", in: 1...300] == 14)
        #expect(applied == before)

        store.settingsFailure = nil

        #expect(store.state.settings.failure == nil)
    }

    // MARK: Looks

    /// As dragging in the panel of colours does.
    @Test func manyColoursAreOneWrite() throws {
        let before = applied

        for blue in 0...50 {
            store[settingColor: "background"] = CGColor(srgbRed: 0, green: 0, blue: Double(blue) / 255, alpha: 1)
            store[settingPaletteColor: 3] = CGColor(srgbRed: 0, green: 0, blue: Double(blue) / 255, alpha: 1)
        }

        #expect(store.state.settings.drafts.count == 2)
        #expect(store.settingsForm.colorHex("background", isDark: false) == "#000032")
        #expect(try text() == Self.start)

        store.send(.settings(.pauseEnded))

        #expect(try text() == Self.start + "background = #000032\npalette = 3=#000032\n")
        #expect(applied == before + 1)
    }

    /// As a well does that writes back the colour it shows.
    @Test func coloursThatAreShownAreNotWritten() throws {
        for row in SettingsPane.colors.groups.flatMap(\.rows) {
            if case .color = row.control {
                store[settingColor: row.id] = store[settingColor: row.id]
            }
        }

        for index in ConfigValueKind.paletteIndices {
            store[settingPaletteColor: index] = store[settingPaletteColor: index]
        }

        store.send(.settings(.pauseEnded))

        #expect(try text() == Self.start)
    }

    @Test func soundThatIsChosenIsHeard() throws {
        store[settingSound: .failed] = "Glass"
        store[settingSound: .failed] = "none"
        store[settingSound: .failed] = nil

        #expect(sounds.played == [.named("Glass"), .named("Basso")])
        #expect(try text() == Self.start)
    }

    /// As the arrow keys go through the list.
    @Test func themesThatAreGoneThroughAreWrittenOnceAndNoneTakesTheLineOut() throws {
        for name in ["Dracula", "Gruvbox", "Nord"] {
            store.settingsTheme.both = name
        }

        #expect(store.settingsTheme == ThemeChoice("Nord"))
        #expect(try text() == Self.start)

        store.send(.settings(.pauseEnded))
        #expect(try text() == Self.start + "theme = Nord\n")

        store.settingsTheme.followsAppearance = true
        store.settingsTheme.dark = "Dracula"
        store.send(.settings(.pauseEnded))
        #expect(try text() == Self.start + "theme = light:Nord,dark:Dracula\n")

        store.settingsTheme.followsAppearance = false
        store.settingsTheme.both = nil
        store.send(.settings(.pauseEnded))
        #expect(try text() == Self.start)
    }

    /// Escape in the list, while the theme that was reached waits to be written, and after.
    @Test(arguments: ["", "theme = Dracula\n", "theme = light:Day , dark:Night\n# mine\n"], [false, true])
    func themeIsPutBackToTheLetter(lines: String, isWritten: Bool) throws {
        let before = Self.start + lines

        try Data(before.utf8).write(to: config)
        store.send(.config(.reloadRequested))

        let setting = store.settingsThemeSetting

        let reached: WritableKeyPath<ThemeChoice, String?> = store.settingsTheme.followsAppearance ? \.dark : \.both

        store.settingsTheme[keyPath: reached] = "Gruvbox"
        store.settingsTheme[keyPath: reached] = "Nord"

        if isWritten {
            store.send(.settings(.pauseEnded))
            #expect(try text() != before)
        }

        store.settingsThemeSetting = setting
        store.send(.settings(.pauseEnded))

        #expect(try text() == before)
        #expect(store.settingsThemeSetting == setting)
    }

    @Test func themeThatWasNotChangedIsNotPutBack() {
        store.settingsThemeSetting = store.settingsThemeSetting

        #expect(store.state.settings.drafts.isEmpty)
    }

    @Test func fontIsWrittenOverTheFirstOneAndTheOthersStay() throws {
        try Data((Self.start + "font-family = Menlo\n# if it is missing\nfont-family = Monaco\n").utf8).write(to: config)
        store.send(.config(.reloadRequested))
        store.settingsFont = "Courier"

        #expect(try text() == Self.start + "font-family = Courier\n# if it is missing\nfont-family = Monaco\n")

        store.settingsFont = nil

        #expect(try text() == Self.start + "# if it is missing\n")
    }
}
