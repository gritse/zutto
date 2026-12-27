//
//  ConfigTests.swift
//  ZuttoTests
//

import AppKit
import Testing
@testable import Zutto

/// The settings that turn a behaviour on or off, and the padding around the terminal.
struct ConfigTests {
    @Test func everyBehaviourIsOnWithoutAConfig() {
        let config = Config()

        #expect(config.savesWindowState)
        #expect(config.restoresTabDirectories)
        #expect(config.restoresClaudeSessions)
        #expect(config.newTabsInheritDirectory)
        #expect(config.newWorkspacesInheritDirectory)
        #expect(config.newWorkspacesTakeFoldersDirectory)
    }

    @Test func tabsAreNotNumberedWithoutAConfig() {
        #expect(!Config().numbersTabs)
    }

    @Test(arguments: [("always", true), ("default", true), ("never", false), ("nonsense", true)])
    func windowSaveStateIsOffOnlyWithNever(value: String, expected: Bool) {
        #expect(Config(values: ["window-save-state": [value]]).savesWindowState == expected)
    }

    @Test(arguments: [("true", true), ("false", false)])
    func tabRestoreWorkingDirectoryIsRead(value: String, expected: Bool) {
        #expect(Config(values: ["tab-restore-working-directory": [value]]).restoresTabDirectories == expected)
    }

    @Test(arguments: [("true", true), ("false", false)])
    func tabRestoreClaudeCodeSessionIsRead(value: String, expected: Bool) {
        #expect(Config(values: ["tab-restore-claude-code-session": [value]]).restoresClaudeSessions == expected)
    }

    @Test(arguments: [("true", true), ("false", false)])
    func tabInheritWorkingDirectoryIsRead(value: String, expected: Bool) {
        #expect(Config(values: ["tab-inherit-working-directory": [value]]).newTabsInheritDirectory == expected)
    }

    @Test(arguments: [("true", true), ("false", false)])
    func workspaceInheritWorkingDirectoryIsRead(value: String, expected: Bool) {
        #expect(Config(values: ["workspace-inherit-working-directory": [value]]).newWorkspacesInheritDirectory == expected)
    }

    @Test(arguments: [("true", true), ("false", false)])
    func folderInheritWorkingDirectoryIsRead(value: String, expected: Bool) {
        #expect(Config(values: ["folder-inherit-working-directory": [value]]).newWorkspacesTakeFoldersDirectory == expected)
    }

    @Test(arguments: [("true", true), ("false", false)])
    func tabNumberingIsRead(value: String, expected: Bool) {
        #expect(Config(values: ["tab-numbering": [value]]).numbersTabs == expected)
    }

    @Test(arguments: [("True", true), ("TRUE", true), ("False", false), ("FALSE", false)])
    func onAndOffAreReadInAnyLetterCase(value: String, expected: Bool) {
        #expect(Config(values: ["tab-numbering": [value]]).numbersTabs == expected)
    }

    @Test func neverIsReadInAnyLetterCase() {
        #expect(!Config(values: ["window-save-state": ["Never"]]).savesWindowState)
    }

    // MARK: window-show-tab-bar

    @Test func tabBarShowsOnlyWithSeveralTabsWithoutAConfig() {
        #expect(Config().tabBarVisibility == .auto)
    }

    @Test(arguments: [
        ("always", TabBarVisibility.always),
        ("auto", .auto),
        ("never", .never),
        ("Auto", .auto),
    ])
    func tabBarVisibilityIsRead(value: String, expected: TabBarVisibility) {
        #expect(Config(values: ["window-show-tab-bar": [value]]).tabBarVisibility == expected)
    }

    @Test(arguments: [
        (TabBarVisibility.always, 0, true),
        (.always, 1, true),
        (.always, 2, true),
        (.auto, 0, false),
        (.auto, 1, false),
        (.auto, 2, true),
        (.never, 0, false),
        (.never, 1, false),
        (.never, 2, false),
    ])
    func tabBarShowsByTheNumberOfTabs(visibility: TabBarVisibility, tabCount: Int, expected: Bool) {
        #expect(visibility.shows(tabCount: tabCount) == expected)
    }

    @Test func unknownTabBarVisibilityKeepsItsDefaultAndIsReported() {
        let config = Config(values: ["window-show-tab-bar": ["sometimes"]])

        #expect(config.tabBarVisibility == .auto)
        #expect(config.unreadableSettings == ["window-show-tab-bar = sometimes"])
    }

    // MARK: macos-titlebar-style

    @Test func titleBarIsTransparentWithoutAConfig() {
        #expect(Config().titlebarStyle == .transparent)
    }

    @Test(arguments: [
        ("transparent", TitlebarStyle.transparent),
        ("native", .native),
        ("Native", .native),
    ])
    func titlebarStyleIsRead(value: String, expected: TitlebarStyle) {
        #expect(Config(values: ["macos-titlebar-style": [value]]).titlebarStyle == expected)
    }

    @Test(arguments: ["tabs", "hidden", "nativ"])
    func titlebarStyleThatIsNotSupportedStaysTransparentAndIsReported(value: String) {
        let config = Config(values: ["macos-titlebar-style": [value]])

        #expect(config.titlebarStyle == .transparent)
        #expect(config.unreadableSettings == ["macos-titlebar-style = \(value)"])
    }

    @Test func workspaceIsPaintedWithTheTerminalBackgroundUnderATransparentTitleBar() {
        let config = Config(values: ["background": ["#1f1f24"]])

        #expect(config.workspaceBackground == config.background)
    }

    @Test func workspaceIsNotPaintedUnderTheNativeTitleBar() {
        let config = Config(values: ["background": ["#1f1f24"], "macos-titlebar-style": ["native"]])

        #expect(config.workspaceBackground == .clear)
    }

    // MARK: window-title

    @Test func windowIsCalledAfterTheSelectedTabWithoutAConfig() {
        #expect(Config().windowTitle == .tab)
    }

    @Test(arguments: [("tab", WindowTitle.tab), ("workspace", .workspace), ("Tab", .tab)])
    func windowTitleIsRead(value: String, expected: WindowTitle) {
        #expect(Config(values: ["window-title": [value]]).windowTitle == expected)
    }

    @Test func unknownWindowTitleKeepsItsDefaultAndIsReported() {
        let config = Config(values: ["window-title": ["path"]])

        #expect(config.windowTitle == .tab)
        #expect(config.unreadableSettings == ["window-title = path"])
    }

    // MARK: clipboard-read, clipboard-write

    @Test func readingTheClipboardAsksAndWritingItIsAllowedWithoutAConfig() {
        #expect(Config().clipboardRead == .ask)
        #expect(Config().clipboardWrite == .allow)
    }

    @Test(arguments: [("ask", ClipboardAccess.ask), ("allow", .allow), ("deny", .deny), ("Deny", .deny)])
    func clipboardAccessIsRead(value: String, expected: ClipboardAccess) {
        let config = Config(values: ["clipboard-read": [value], "clipboard-write": [value]])

        #expect(config.clipboardRead == expected)
        #expect(config.clipboardWrite == expected)
    }

    @Test func unknownClipboardAccessKeepsItsDefaultAndIsReported() {
        let config = Config(values: ["clipboard-read": ["maybe"], "clipboard-write": ["sometimes"]])

        #expect(config.clipboardRead == .ask)
        #expect(config.clipboardWrite == .allow)
        #expect(config.unreadableSettings == ["clipboard-read = maybe", "clipboard-write = sometimes"])
    }

    // MARK: mouse-scroll-multiplier

    @Test func scrollingFollowsGhosttyWithoutAConfig() {
        #expect(Config().scrollMultiplier == ScrollMultiplier(precision: 1, discrete: 3))
    }

    @Test(arguments: [
        ("2", ScrollMultiplier(precision: 2, discrete: 2)),
        ("precision:0.5,discrete:5", ScrollMultiplier(precision: 0.5, discrete: 5)),
        ("discrete: 6 , precision: 2", ScrollMultiplier(precision: 2, discrete: 6)),
        ("Discrete:4", ScrollMultiplier(precision: 1, discrete: 4)),
        ("precision:0.25", ScrollMultiplier(precision: 0.25, discrete: 3)),
    ])
    func scrollMultiplierIsRead(value: String, expected: ScrollMultiplier) {
        #expect(Config(values: ["mouse-scroll-multiplier": [value]]).scrollMultiplier == expected)
    }

    @Test(arguments: [
        ("0", ScrollMultiplier(precision: 0.01, discrete: 0.01)),
        ("discrete:20000", ScrollMultiplier(precision: 1, discrete: 10_000)),
    ])
    func scrollMultiplierOutsideItsRangeIsMovedToTheNearestEnd(value: String, expected: ScrollMultiplier) {
        #expect(Config(values: ["mouse-scroll-multiplier": [value]]).scrollMultiplier == expected)
    }

    @Test(arguments: ["fast", "discrete", "wheel:3", "discrete:many"])
    func unreadableScrollMultiplierKeepsItsDefaultAndIsReported(value: String) {
        let config = Config(values: ["mouse-scroll-multiplier": [value]])

        #expect(config.scrollMultiplier == ScrollMultiplier())
        #expect(config.unreadableSettings == ["mouse-scroll-multiplier = \(value)"])
    }

    // MARK: window-show-toolbar

    @Test func windowHasToolbarWithoutAConfig() {
        #expect(Config().showsToolbar)
    }

    @Test(arguments: [("true", true), ("True", true), ("false", false)])
    func windowToolbarIsRead(value: String, expected: Bool) {
        #expect(Config(values: ["window-show-toolbar": [value]]).showsToolbar == expected)
    }

    @Test func mistypedWindowToolbarStaysOnAndIsReported() {
        let config = Config(values: ["window-show-toolbar": ["yes"]])

        #expect(config.showsToolbar)
        #expect(config.unreadableSettings == ["window-show-toolbar = yes"])
    }

    // MARK: metal-renderer

    @Test func terminalDrawsWithoutMetalWithoutAConfig() {
        #expect(!Config().usesMetalRenderer)
    }

    @Test(arguments: [("true", true), ("True", true), ("false", false)])
    func metalRendererIsRead(value: String, expected: Bool) {
        #expect(Config(values: ["metal-renderer": [value]]).usesMetalRenderer == expected)
    }

    @Test func mistypedMetalRendererStaysOffAndIsReported() {
        let config = Config(values: ["metal-renderer": ["on"]])

        #expect(!config.usesMetalRenderer)
        #expect(config.unreadableSettings == ["metal-renderer = on"])
    }

    // MARK: Workspace title

    @Test func workspaceIsCalledAfterItsFirstTabUnlessToldOtherwise() {
        #expect(Config().workspaceTitle == .tab)
        #expect(Config(values: ["workspace-title": ["tab"]]).workspaceTitle == .tab)
        #expect(Config(values: ["workspace-title": ["Directory"]]).workspaceTitle == .directory)
    }

    @Test func unknownWorkspaceTitleFollowsTheTabAndIsReported() {
        let config = Config(values: ["workspace-title": ["folder"]])

        #expect(config.workspaceTitle == .tab)
        #expect(config.unreadableSettings == ["workspace-title = folder"])
    }

    // MARK: Closing a workspace with its last tab

    @Test func workspaceClosesWithItsLastTabUnlessToldNotTo() {
        #expect(Config().closesWorkspaceWithLastTab)
        #expect(Config(values: ["workspace-close-on-last-tab": ["true"]]).closesWorkspaceWithLastTab)
        #expect(!Config(values: ["workspace-close-on-last-tab": ["false"]]).closesWorkspaceWithLastTab)
    }

    // MARK: background-sessions

    @Test func tabsRunInBackgroundSessionsWithoutAConfig() {
        #expect(Config().usesBackgroundSessions)
        #expect(ConfigSetting.named("background-sessions")?.defaultValue == "true")
    }

    @Test(arguments: [("true", true), ("True", true), ("false", false), ("FALSE", false)])
    func backgroundSessionsIsRead(value: String, expected: Bool) {
        #expect(Config(values: ["background-sessions": [value]]).usesBackgroundSessions == expected)
    }

    /// Only `false` switches them off: a word that reads as no elsewhere keeps them on.
    @Test(arguments: ["yes", "no", "off", "0", "flase"])
    func mistypedBackgroundSessionsStaysOnAndIsReported(value: String) {
        let config = Config(values: ["background-sessions": [value]])

        #expect(config.usesBackgroundSessions)
        #expect(config.unreadableSettings == ["background-sessions = \(value)"])
    }

    /// The setting's old name is read no more: it is a key like any other Zutto does
    /// not have, named in the log, and the sessions stay on whatever it says.
    @Test(arguments: ["true", "false"])
    func oldNameOfBackgroundSessionsIsAnUnknownKey(value: String) {
        let config = Config(values: ["experimental-relay": [value]])

        #expect(ConfigSetting.named("experimental-relay") == nil)
        #expect(config.usesBackgroundSessions)
        #expect(config.unknownKeys == ["experimental-relay"])
        #expect(config.unreadableSettings.isEmpty)
    }

    /// Comparing a painted view with its session's terminal writes out the whole
    /// scrollback, so it is asked for, and not done otherwise.
    @Test(arguments: [("true", true), ("false", false)])
    func comparingRepaintsIsOffUnlessAskedFor(value: String, expected: Bool) {
        #expect(!Config().comparesRepaints)
        #expect(Config(values: ["experimental-relay-compare": [value]]).comparesRepaints == expected)
    }

    // MARK: Values that cannot be read

    @Test(arguments: ["flase", "no", "off", "0", "yes"])
    func mistypedSwitchKeepsItsDefaultAndIsReported(value: String) {
        let config = Config(values: ["tab-numbering": [value]])

        #expect(!config.numbersTabs)
        #expect(config.unreadableSettings == ["tab-numbering = \(value)"])
    }

    @Test(arguments: [
        "background-sessions",
        "experimental-relay-compare",
        "font-thicken",
        "metal-renderer",
        "tab-restore-claude-code-session",
        "tab-restore-working-directory",
        "tab-inherit-working-directory",
        "tab-numbering",
        "window-show-toolbar",
        "workspace-close-on-last-tab",
    ])
    func everySwitchReportsAValueItCannotRead(key: String) {
        #expect(Config(values: [key: ["maybe"]]).unreadableSettings == ["\(key) = maybe"])
    }

    @Test func unknownWindowSaveStateKeepsSavingAndIsReported() {
        let config = Config(values: ["window-save-state": ["nver"]])

        #expect(config.savesWindowState)
        #expect(config.unreadableSettings == ["window-save-state = nver"])
    }

    @Test func readableValuesAreNotReported() {
        let config = Config(values: [
            "font-thicken": ["false"],
            "tab-numbering": ["True"],
            "tab-inherit-working-directory": ["false"],
            "window-save-state": ["default"],
            "window-show-tab-bar": ["auto"],
            "macos-titlebar-style": ["native"],
            "window-show-toolbar": ["true"],
            "window-title": ["tab"],
            "font-size": ["14"],
        ])

        #expect(config.unreadableSettings.isEmpty)
    }

    @Test func valueTheTableOfSettingsDoesNotTakeKeepsTheDefault() {
        let config = Config(values: ["window-padding-x": ["-4"], "font-size": ["0"]])

        #expect(config.number("window-padding-x") == nil)
        #expect(config.unreadableSettings == ["font-size = 0", "window-padding-x = -4"])
    }

    @Test func keysZuttoDoesNotHaveAreNamed() {
        let config = Config(values: ["shell-integration-features": ["no-cursor"], "font-size": ["14"], "cursor-style": ["bar"]])

        #expect(config.unknownKeys == ["cursor-style", "shell-integration-features"])
    }

    /// Tabs are named after the command that runs unless the config says `none`: a
    /// value that is neither of the two, as a shell's name from a Ghostty config, is
    /// no value, and is named as one that cannot be read.
    @Test func shellIntegrationIsOnUnlessTheConfigSaysNone() {
        #expect(Config().integratesShells)
        #expect(Config().shellIntegration == "detect")
        #expect(Config(values: ["shell-integration": ["detect"]]).integratesShells)
        #expect(!Config(values: ["shell-integration": ["none"]]).integratesShells)
        #expect(Config(values: ["shell-integration": ["None"]]).shellIntegration == "none")
        #expect(Config(values: ["shell-integration": ["none", "detect"]]).integratesShells)

        let named = Config(values: ["shell-integration": ["zsh"]])

        #expect(named.integratesShells)
        #expect(named.shellIntegration == "detect")
        #expect(named.unreadableSettings == ["shell-integration = zsh"])
    }

    @Test func fontFamiliesAreFallbacksInOrderAfterTheLastEmptyValue() {
        let config = Config(values: ["font-family": ["Old", "", "First", "Second"]])

        #expect(config.fontFamilies == ["First", "Second"])
    }

    @Test func configWithoutSettingsReportsNothing() {
        #expect(Config().unreadableSettings.isEmpty)
    }

    @Test func lastValueOfARepeatedSettingWins() {
        #expect(Config(values: ["tab-numbering": ["false", "true"]]).numbersTabs)
    }

    // MARK: Padding

    @Test func paddingIsTenPointsWithoutAConfig() {
        #expect(Config().paddingX == 10)
        #expect(Config().paddingY == 10)
    }

    @Test func paddingFromTheConfigReplacesTheDefaultOnItsAxisOnly() {
        let config = Config(values: ["window-padding-x": ["4"]])

        #expect(config.paddingX == 4)
        #expect(config.paddingY == 10)
    }

    @Test func paddingCanBeTurnedOff() {
        let config = Config(values: ["window-padding-x": ["0"], "window-padding-y": ["0"]])

        #expect(config.paddingX == 0)
        #expect(config.paddingY == 0)
    }
}
