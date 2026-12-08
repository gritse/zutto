//
//  Config.swift
//  Hangar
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
    /// use the last one.
    private let values: [String: [String]]

    /// Which key each command is on: the defaults with every `keybind` line applied.
    let keybindings: Keybindings

    init(values: [String: [String]] = [:]) {
        self.values = values
        keybindings = Keybindings(lines: values["keybind"] ?? [])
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

    /// Whether a new tab starts in the directory of the selected tab's shell.
    var newTabsInheritDirectory: Bool { bool("tab-inherit-working-directory") }

    /// Whether a new workspace that names no machine (⌘N, a "+" without one) follows the
    /// selected tab of the selected workspace: it is made on that tab's machine, its
    /// shell in that tab's directory where the window knows it. On unless
    /// `workspace-inherit-working-directory = false`: then it is made on this Mac, at home.
    var newWorkspacesFollowSelectedTab: Bool { bool("workspace-inherit-working-directory") }

    /// Whether a tab without a name or a terminal title shows its position in the strip.
    /// With numbering off it shows the directory its shell is in. Off unless
    /// `tab-numbering = true`.
    var numbersTabs: Bool { bool("tab-numbering", default: false) }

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
    var showsToolbar: Bool { bool("window-show-toolbar", default: false) }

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
        guard let value = string(attention.soundSetting) ?? string("attention-sound") else {
            return attention.defaultSound
        }

        guard value.lowercased() != "default" else {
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
    /// ask, before it reaches the window. Experimental, and off unless
    /// `experimental-relay = true`: the old in-app view, whose shells are the app's.
    /// Read once, when the window first appears (`WorkspacesState.usesCatalogOnThisMac`).
    var usesRelay: Bool { bool("experimental-relay", default: false) }

    /// Whether a terminal view that was painted from its session is compared with the
    /// session's headless terminal, and the log says whether the two agree. It writes
    /// out the view's whole scrollback on the main actor at every attach, so it is
    /// for looking into the paint, and off unless `experimental-relay-compare = true`.
    var comparesRepaints: Bool { bool("experimental-relay-compare", default: false) }

    // MARK: Values that could not be read

    /// The settings with a value this version does not understand, as `key = value`. Each
    /// of them keeps its default, and the loader names them in the log, so that a typo
    /// such as `font-thicken = flase` does not pass unnoticed.
    var unreadableSettings: [String] {
        var unreadable: [String] = []

        for key in Self.switches {
            if let value = string(key), Self.bool(value) == nil {
                unreadable.append("\(key) = \(value)")
            }
        }

        if let value = string("window-save-state"), !Self.windowSaveStates.contains(value.lowercased()) {
            unreadable.append("window-save-state = \(value)")
        }

        if let value = string("window-show-tab-bar"), TabBarVisibility(rawValue: value.lowercased()) == nil {
            unreadable.append("window-show-tab-bar = \(value)")
        }

        if let value = string("macos-titlebar-style"), TitlebarStyle(rawValue: value.lowercased()) == nil {
            unreadable.append("macos-titlebar-style = \(value)")
        }

        if let value = string("window-title"), WindowTitle(rawValue: value.lowercased()) == nil {
            unreadable.append("window-title = \(value)")
        }

        if let value = string("workspace-title"), WorkspaceTitle(rawValue: value.lowercased()) == nil {
            unreadable.append("workspace-title = \(value)")
        }

        if let value = string("mouse-scroll-multiplier"), ScrollMultiplier(value) == nil {
            unreadable.append("mouse-scroll-multiplier = \(value)")
        }

        return unreadable
    }

    /// The settings that are on or off. All of them are on unless turned off, except
    /// `experimental-relay`, `metal-renderer`, `tab-numbering` and `window-show-toolbar`,
    /// which are off unless turned on.
    private static let switches = [
        "attention-sound-in-focused-tab",
        "experimental-relay",
        "experimental-relay-compare",
        "font-thicken",
        "metal-renderer",
        "tab-restore-claude-code-session",
        "tab-restore-working-directory",
        "tab-inherit-working-directory",
        "tab-numbering",
        "window-show-toolbar",
        "workspace-close-on-last-tab",
        "workspace-inherit-working-directory",
    ]

    private static let windowSaveStates = ["always", "default", "never"]

    // MARK: Reading values

    /// Every value given for a key that repeats, in order.
    func strings(_ key: String) -> [String] {
        values[key] ?? []
    }

    /// The value of a key that is given once: the last one, when it is given more often.
    func string(_ key: String) -> String? {
        guard let value = values[key]?.last, !value.isEmpty else {
            return nil
        }

        return value
    }

    /// A setting that is on or off. It has its default, which is on for most, when it is
    /// not given or cannot be read.
    func bool(_ key: String, default defaultValue: Bool = true) -> Bool {
        string(key).flatMap(Self.bool) ?? defaultValue
    }

    /// Reads `true` or `false`, in any letter case. Anything else is not a value.
    private static func bool(_ text: String) -> Bool? {
        switch text.lowercased() {
        case "true": true
        case "false": false
        default: nil
        }
    }

    func number(_ key: String) -> CGFloat? {
        guard let text = string(key), let number = Double(text) else {
            return nil
        }

        return CGFloat(number)
    }
}
