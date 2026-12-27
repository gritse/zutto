//
//  ConfigSetting+All.swift
//  Zutto
//

// The table of every setting Zutto has, in the order the settings reference lists
// them: how the app behaves here, and how the terminal looks and types in
// `ConfigSetting+Looks.swift`.

nonisolated extension ConfigSetting {
    /// Every setting Zutto has.
    static let all = behaviour + looks + keys + experimental

    /// The setting with this key, or `nil` for a key Zutto does not have.
    static func named(_ key: String) -> ConfigSetting? {
        byKey[key]
    }

    private static let byKey = Dictionary(all.map { ($0.key, $0) }) { first, _ in first }

    private static let sound = ConfigValueKind.text("a system sound such as Glass, the path of a sound file, none, or default")

    static let behaviour: [ConfigSetting] = [
        ConfigSetting(key: "background-sessions", kind: .bool, defaultValue: "true",
                      meaning: "Whether this Mac's tabs run in sessions that Zutto Agent holds, which keep running when Zutto quits and are there again at the next launch. Zutto installs the agent and adds it as a login item. false keeps the tabs in the app, where they end when it quits. Only true or false: any other value keeps it on. Read when the window first opens."),
        ConfigSetting(key: "auto-update", kind: .choice(["check", "off"]), defaultValue: "check",
                      meaning: "Whether Zutto looks for a new version by itself, once a day, and offers it. off never looks; Check for Updates… in the Zutto menu still does when you choose it. Looking asks GitHub for one small file and sends nothing about you or your Mac."),
        ConfigSetting(key: "auto-update-channel", kind: .choice(["stable", "beta"]), defaultValue: "stable",
                      meaning: "Which versions are offered: stable, the releases, or beta, those and the versions still being tried out."),
        ConfigSetting(key: "window-save-state", kind: .choice(["always", "default", "never"]), defaultValue: "default",
                      meaning: "Whether the layout of workspaces and tabs is kept between launches. never forgets it."),
        ConfigSetting(key: "tab-restore-working-directory", kind: .bool, defaultValue: "true",
                      meaning: "Whether a restored tab starts in the directory its last shell was in."),
        ConfigSetting(key: "tab-restore-claude-code-session", kind: .bool, defaultValue: "true",
                      meaning: "Whether a Claude Code session that runs in a tab comes back in that tab after a relaunch."),
        ConfigSetting(key: "tab-restore-programs", kind: .programNames, defaultValue: "no programs",
                      meaning: "The programs that come back with their tabs, as lazygit, btop: a tab that ran one has it started again, with the arguments it had, when its session is started again, as after a restart of the Mac or with Start Again. A program is named by its own name, without its folder and not by an alias for it, and a script by its own name, as tui.py. One that ended by itself does not come back, and neither do variables set in front of the command. Not for Claude Code, which has the setting above, and not with background-sessions off. A Linux machine in your list follows the Zutto that connected to it last; a Mac in your list follows its own config."),
        ConfigSetting(key: "tab-inherit-working-directory", kind: .bool, defaultValue: "true",
                      meaning: "Whether a new tab starts in the directory of the selected tab's shell."),
        ConfigSetting(key: "split-inherit-working-directory", kind: .bool, defaultValue: "true",
                      meaning: "Whether a new pane of a split tab starts in the directory of the focused pane's shell. Ghostty's name and default."),
        ConfigSetting(key: "focus-follows-mouse", kind: .bool, defaultValue: "false",
                      meaning: "Whether the pane of a split tab under the pointer takes the focus, without a click, while the window has the keyboard. Ghostty's name and default."),
        ConfigSetting(key: "workspace-inherit-working-directory", kind: .bool, defaultValue: "true",
                      meaning: "Whether a new workspace starts in the directory of the selected tab's shell; one made on a machine's header, in that of the tab selected last on that machine. false starts it at home. One made on a folder goes by folder-inherit-working-directory first."),
        ConfigSetting(key: "folder-inherit-working-directory", kind: .bool, defaultValue: "true",
                      meaning: "Whether a new workspace made with the + on a folder in the sidebar, or with New Workspace in Folder, starts in the directory most of the folder's workspaces are in, each by its selected tab; where as many are in another, the one used last decides. Goes before workspace-inherit-working-directory, which decides for a folder that is empty or whose directories are not known. false starts it where one made on the machine's header does. New Workspace (⌘N) does not go by it, also in a folder."),
        ConfigSetting(key: "shell-integration", kind: .choice(["detect", "none"]), defaultValue: "detect",
                      meaning: "Whether a tab is named after the command that runs in it, and after its folder again at the prompt: detect has zsh, and bash from 4.4, read a small script of Zutto's as they start, which sets the title; none starts every shell as it is. fish, other shells and the bash that comes with macOS get no script. A title your own prompt sets, and a program's own, still win, and so does a name you gave the tab. Counts for shells started afterwards; a tab on a Mac in your list follows that Mac's own config. Ghostty's name, and two of its values."),
        ConfigSetting(key: "remote-image-paste", kind: .bool, defaultValue: "true",
                      meaning: "Whether an image pasted into a tab on another machine, or dropped onto it, is sent there and pasted as its path there: ⌘V with image files or a picture, ⌃V with one where Claude Code runs, and image files dropped onto the terminal. false pastes as in a tab on this Mac."),
        ConfigSetting(key: "clipboard-read", kind: .choice(["ask", "allow", "deny"]), defaultValue: "ask",
                      meaning: "What a program in a tab gets when it asks for the clipboard's text (OSC 52): ask shows you what it would get first, allow gives it at once, deny gives it an empty clipboard. A program is answered an empty clipboard too when you deny it, and when Zutto is not there to ask."),
        ConfigSetting(key: "clipboard-write", kind: .choice(["allow", "ask", "deny"]), defaultValue: "allow",
                      meaning: "Whether a program in a tab may replace the clipboard's text (OSC 52): allow writes it at once, ask shows you the text first, deny writes nothing."),
        ConfigSetting(key: "workspace-close-on-last-tab", kind: .bool, defaultValue: "true",
                      meaning: "Whether a workspace closes with its last tab. false keeps it in the sidebar without tabs."),
        ConfigSetting(key: "tab-numbering", kind: .bool, defaultValue: "false",
                      meaning: "Whether a tab without a name or a title shows its position in the strip, and not its directory."),
        ConfigSetting(key: "window-width", kind: .wholeNumber(minimum: 0), defaultValue: "0",
                      meaning: "The window's width when it opens, in terminal columns, with the sidebar beside them: less than 10 counts as 10, and the screen is the most. 0 means not set: unless both are set, the window opens at the size it was last left at. Reading the config again does not resize it."),
        ConfigSetting(key: "window-height", kind: .wholeNumber(minimum: 0), defaultValue: "0",
                      meaning: "The window's height when it opens, in terminal rows, with the title bar and the tab strip above them: less than 4 counts as 4, and the screen is the most. 0 means not set, as for window-width."),
        ConfigSetting(key: "window-show-tab-bar", kind: .choice(TabBarVisibility.allCases.map(\.rawValue)), defaultValue: "auto",
                      meaning: "When a workspace shows its tab strip. auto shows it with more than one tab."),
        ConfigSetting(key: "window-show-toolbar", kind: .bool, defaultValue: "true",
                      meaning: "Whether the window has a toolbar with the buttons that hide the sidebar and add a workspace."),
        ConfigSetting(key: "macos-titlebar-style", kind: .choice(TitlebarStyle.allCases.map(\.rawValue)), defaultValue: "transparent",
                      meaning: "How the title bar looks: see-through over the terminal's background, or the system's own."),
        ConfigSetting(key: "window-title", kind: .choice(WindowTitle.allCases.map(\.rawValue)), defaultValue: "tab",
                      meaning: "What the title bar reads: what the selected tab shows, or the selected workspace's name."),
        ConfigSetting(key: "workspace-title", kind: .choice(WorkspaceTitle.allCases.map(\.rawValue)), defaultValue: "tab",
                      meaning: "What a workspace without a name is called: what its first tab shows, or that tab's directory."),
        ConfigSetting(key: "mouse-scroll-multiplier", kind: .scrollMultiplier, defaultValue: "precision:1,discrete:3",
                      meaning: "How far the trackpad (precision) and a notch of a mouse wheel (discrete) scroll, from 0.01 to 10000."),
        ConfigSetting(key: "attention-sound", kind: sound, defaultValue: "default",
                      meaning: "The sound of a tab that starts asking for attention, whatever the reason."),
        ConfigSetting(key: "attention-sound-needs-input", kind: sound, defaultValue: "default",
                      meaning: "The sound of a tab whose program needs input. Wins over attention-sound."),
        ConfigSetting(key: "attention-sound-finished", kind: sound, defaultValue: "default",
                      meaning: "The sound of a tab whose program finished. Wins over attention-sound."),
        ConfigSetting(key: "attention-sound-failed", kind: sound, defaultValue: "default",
                      meaning: "The sound of a tab whose program failed. Wins over attention-sound."),
        ConfigSetting(key: "attention-sound-in-focused-tab", kind: .bool, defaultValue: "true",
                      meaning: "Whether a program that needs input is heard in the tab you are looking at."),
    ]

    static let experimental: [ConfigSetting] = [
        ConfigSetting(key: "experimental-relay-compare", kind: .bool, defaultValue: "false",
                      meaning: "Experimental: compares a repainted terminal with its session's, and says in the log whether they agree."),
    ]
}
