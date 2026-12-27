//
//  Config.swift
//  Zutto
//

import Foundation

/// The settings in Ghostty's `key = value` vocabulary, already read from wherever they
/// are stored: how the app behaves, and which keys the commands are on. A setting that
/// was not given falls back to its default.
///
/// How the terminal looks is read from the same values in `Config+Appearance.swift`,
/// which keeps AppKit and SwiftTerm out of this file.
nonisolated struct Config: Equatable, Sendable {
    /// Every value given for a key, in order: `palette` and `keybind` repeat, other keys
    /// use the last one. Read through `Config+Reading.swift`, which keeps to the table of
    /// settings.
    let values: [String: [String]]

    /// The values the config file itself gives, without a theme's: what the settings
    /// window can take back.
    let own: [String: [String]]

    /// Which key each command is on: the defaults with every `keybind` line applied.
    let keybindings: Keybindings

    /// Whether the config could not be read when these settings were to be read anew,
    /// though it is there, or a link leads to where it should be. They are then not
    /// what the person's config says now: the window keeps what it had, and no agent
    /// is told them (`MachineCatalog.settings`), so that a file that cannot be read
    /// for a moment empties no list an agent keeps.
    var couldNotBeRead = false

    /// What a loader gives for a file that is there and cannot be read: nothing to go
    /// by.
    static let unread: Config = {
        var config = Config()

        config.couldNotBeRead = true

        return config
    }()

    /// - Parameter own: What the config file gives, when a theme gives some of the values.
    init(values: [String: [String]] = [:], own: [String: [String]]? = nil) {
        self.values = values
        self.own = own ?? values
        keybindings = Keybindings(lines: values["keybind"] ?? [])
    }

    /// The settings with other values, for keys other than `keybind`, whose lines are not
    /// read again.
    func with(values: [String: [String]], own: [String: [String]]) -> Config {
        var config = Config(values: values, own: own, keybindings: keybindings)

        config.couldNotBeRead = couldNotBeRead

        return config
    }

    private init(values: [String: [String]], own: [String: [String]], keybindings: Keybindings) {
        self.values = values
        self.own = own
        self.keybindings = keybindings
    }

    // MARK: Behaviour

    /// Whether the layout of workspaces and tabs is kept between launches. Off with
    /// `window-save-state = never`; Ghostty's other values, `always` and `default`, keep it.
    var savesWindowState: Bool { string("window-save-state")?.lowercased() != "never" }

    /// Whether a restored tab starts in the directory its last shell was in.
    var restoresTabDirectories: Bool { bool("tab-restore-working-directory") }

    /// Whether a Claude Code session that runs in a tab is brought back in that tab after
    /// a relaunch. On unless `tab-restore-claude-code-session = false`. With it off, no
    /// session is asked for, kept or resumed, and Claude Code is never run to ask.
    var restoresClaudeSessions: Bool { bool("tab-restore-claude-code-session") }

    /// The programs that come back with their tabs, by their names, from
    /// `tab-restore-programs`: none, when it is not given or cannot be read. They are
    /// what an agent is told (`CatalogSettings.restorePrograms`), which starts a
    /// session's program again with its session.
    var restoredPrograms: [String] { string("tab-restore-programs").flatMap(ConfigValueKind.programNames) ?? [] }

    /// Whether an image pasted into a tab on another machine, or dropped onto it, is
    /// sent there and pasted as its path there (`ImagePasteTrigger`). On unless
    /// `remote-image-paste = false`: then a paste there is what it is on this Mac.
    var sendsPastedImages: Bool { bool("remote-image-paste") }

    /// What `shell-integration` says, in lower case: `detect`, which it is when the
    /// config says nothing that can be read, or `none`. It is the word an agent is
    /// told (`CatalogSettings.shellIntegration`).
    var shellIntegration: String { choice("shell-integration") }

    /// Whether a shell that has one is started with the script that names its tab
    /// after the command that runs. On unless `shell-integration = none`.
    var integratesShells: Bool { shellIntegration != "none" }

    /// Whether a new tab starts in the directory of the selected tab's shell.
    var newTabsInheritDirectory: Bool { bool("tab-inherit-working-directory") }

    /// Whether a new pane starts in the directory of the focused pane's shell.
    var splitsInheritDirectory: Bool { bool("split-inherit-working-directory") }

    /// Whether the pane under the pointer takes the focus without a click.
    var focusFollowsMouse: Bool { bool("focus-follows-mouse") }

    /// Whether a new workspace starts its shell in the directory of the selected tab's
    /// shell, where the window knows it: one that names no machine (⌘N, a "+" without
    /// one), made on the selected workspace's machine either way, and one made on a
    /// machine's header or in New Workspace On, from the tab of that machine selected
    /// most recently when the selected one is elsewhere. On unless
    /// `workspace-inherit-working-directory = false`: then it starts at home there. One
    /// made on a folder goes by `newWorkspacesTakeFoldersDirectory` first.
    var newWorkspacesInheritDirectory: Bool { bool("workspace-inherit-working-directory") }

    /// Whether a new workspace made on a folder in the sidebar starts its shell in the
    /// directory most of the folder's workspaces are in
    /// (`WorkspacesState.commonDirectory(of:)`), whatever
    /// `workspace-inherit-working-directory` says, which decides for a folder that is
    /// empty or whose directories are not known, and without this one. On unless
    /// `folder-inherit-working-directory = false`.
    var newWorkspacesTakeFoldersDirectory: Bool { bool("folder-inherit-working-directory") }

    /// Whether a tab without a name or a terminal title shows its position in the strip.
    /// With numbering off it shows the directory its shell is in. Off unless
    /// `tab-numbering = true`.
    var numbersTabs: Bool { bool("tab-numbering") }

    /// Whether a workspace closes together with its last tab, however the tab goes away.
    /// On unless `workspace-close-on-last-tab = false`: then the workspace stays in the
    /// sidebar with no tabs. The window's only workspace stays either way.
    var closesWorkspaceWithLastTab: Bool { bool("workspace-close-on-last-tab") }

    /// When a workspace shows its tab strip, from `window-show-tab-bar`: `always`, `auto` for
    /// only with more than one tab, or `never`. Auto, when it is not given or cannot be read.
    var tabBarVisibility: TabBarVisibility {
        guard let value = string("window-show-tab-bar") else {
            return .auto
        }

        return TabBarVisibility(rawValue: value.lowercased()) ?? .auto
    }

    /// How the window's title bar looks, from `macos-titlebar-style`: `transparent` or
    /// `native`. Transparent, when it is not given or cannot be read.
    var titlebarStyle: TitlebarStyle {
        guard let value = string("macos-titlebar-style") else {
            return .transparent
        }

        return TitlebarStyle(rawValue: value.lowercased()) ?? .transparent
    }

    /// What the window's title bar reads, from `window-title`: `tab` for what the selected
    /// tab shows in the tab strip, or `workspace` for the name of the selected workspace.
    /// The tab, when it is not given or cannot be read.
    var windowTitle: WindowTitle {
        guard let value = string("window-title") else {
            return .tab
        }

        return WindowTitle(rawValue: value.lowercased()) ?? .tab
    }

    /// What a workspace the person has not named is called, from `workspace-title`: `tab`
    /// for what its first tab shows in the tab strip, or `directory` for the name of the
    /// directory that tab's shell is in. The tab, when it is not given or cannot be read.
    var workspaceTitle: WorkspaceTitle {
        guard let value = string("workspace-title") else {
            return .tab
        }

        return WorkspaceTitle(rawValue: value.lowercased()) ?? .tab
    }

    /// Whether the window has a toolbar, holding the buttons that hide the sidebar and add
    /// a workspace. It makes the title bar taller. Off unless `window-show-toolbar = true`:
    /// the sidebar then has the button that adds a workspace at its bottom.
    var showsToolbar: Bool { bool("window-show-toolbar") }

    /// The size the window opens at, in the terminal's columns and rows, from
    /// `window-width` and `window-height`. `nil` unless both are given and more than 0:
    /// then the window opens at the size it was last left at.
    var windowGrid: WindowGrid? {
        guard let columns = string("window-width").flatMap(Int.init), let rows = string("window-height").flatMap(Int.init) else {
            return nil
        }

        return WindowGrid(columns: columns, rows: rows)
    }

    /// How far the trackpad and the mouse wheel scroll, from `mouse-scroll-multiplier`.
    /// Ghostty's defaults, 1 for precise devices and 3 lines a wheel notch, when it is not
    /// given or cannot be read.
    var scrollMultiplier: ScrollMultiplier {
        string("mouse-scroll-multiplier").flatMap(ScrollMultiplier.init) ?? ScrollMultiplier()
    }

    /// The sound for a tab that starts asking for attention, or `nil` for none.
    ///
    /// `attention-sound` sets it for every reason, and `attention-sound-needs-input`,
    /// `attention-sound-finished` and `attention-sound-failed` for one of them. A value
    /// is the name of a system sound such as `Glass`, the path of a sound file, `none`,
    /// or `default` for the sound the reason has when no setting covers it.
    func attentionSound(for attention: Attention) -> AttentionSound? {
        guard let value = string(attention.soundSetting) ?? string(Attention.soundSetting(for: nil)) else {
            return attention.defaultSound
        }

        guard value.lowercased() != AttentionSound.ownWord else {
            return attention.defaultSound
        }

        return AttentionSound(value)
    }

    /// Whether a program that needs input is heard in the tab the person is looking at,
    /// where its question may still go unnoticed. On unless
    /// `attention-sound-in-focused-tab = false`. Finishing and failing make no sound
    /// there in any case, because that tab does not ask for attention then.
    var soundsInFocusedTab: Bool { bool("attention-sound-in-focused-tab") }

    /// Whether this Mac's workspaces and tabs are its agent's catalog (0.6): each tab's
    /// shell runs in a session of its own, which outlives the app: quitting leaves it
    /// running, and the next launch shows the tab as it is by then. The shell's output
    /// passes the session's headless terminal, which answers the questions programs
    /// ask, before it reaches the window. On unless `background-sessions = false`:
    /// the old in-app view, whose shells are the app's and end when it quits. Read
    /// once, when the window first appears (`WorkspacesState.usesCatalogOnThisMac`).
    var usesBackgroundSessions: Bool { bool("background-sessions") }

    /// Whether a terminal view that was painted from its session is compared with the
    /// session's headless terminal, and the log says whether the two agree. It writes
    /// out the view's whole scrollback on the main actor at every attach, so it is
    /// for looking into the paint, and off unless `experimental-relay-compare = true`.
    var comparesRepaints: Bool { bool("experimental-relay-compare") }
}
