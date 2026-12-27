//
//  SettingsPane+All.swift
//  Zutto
//

import Foundation

// The panes of the settings window, in the order of its tabs. The words here are for
// somebody who looks at the window; the table of settings has its own, for somebody who
// writes the config (`ConfigSetting.meaning`).

nonisolated extension SettingsPane {
    static let all = [general, appearance, colors, window, terminal, sounds, machines, shortcuts, advanced]

    static let general = SettingsPane(title: "General", symbol: "gearshape", groups: [
        SettingsGroup(
            SettingsRow(["background-sessions"], label: "Sessions:", .toggle("Keep tabs running when Zutto quits"),
                        explanation: "Zutto Agent holds this Mac’s tabs and brings them back. Takes effect the next time Zutto opens.")
        ),
        SettingsGroup(
            SettingsRow(["window-save-state"], label: "At launch:", .toggle("Bring back workspaces and tabs", on: "default", off: "never")),
            SettingsRow(["tab-restore-working-directory"], .toggle("Start restored tabs in the folder they were in")),
            SettingsRow(["tab-restore-claude-code-session"], .toggle("Bring Claude Code sessions back in their tabs")),
            SettingsRow(["tab-restore-programs"], label: "Also bring back:", .programs,
                        explanation: "Programs that are started again in the tabs that ran them, with the arguments they had.")
        ),
        SettingsGroup(
            SettingsRow(["tab-inherit-working-directory"], label: "Start in the current folder:", .toggle("New tabs")),
            SettingsRow(["split-inherit-working-directory"], .toggle("New panes of a split tab")),
            SettingsRow(["workspace-inherit-working-directory"], .toggle("New workspaces"),
                        explanation: "Otherwise they start in your home folder.")
        ),
        SettingsGroup(
            SettingsRow(["folder-inherit-working-directory"], label: "In a sidebar folder:", .toggle("Start new workspaces where most of its workspaces are"),
                        explanation: "For + and New Workspace in Folder. ⌘N goes by the setting above.")
        ),
        SettingsGroup(
            SettingsRow(["workspace-close-on-last-tab"], label: "Workspaces:", .toggle("Close a workspace with its last tab"),
                        explanation: "Otherwise it stays in the sidebar without tabs.")
        ),
        SettingsGroup(
            SettingsRow(["auto-update"], label: "Updates:", .toggle("Check for updates once a day", on: "check", off: "off"),
                        explanation: "Sends nothing about you or your Mac."),
            SettingsRow(["auto-update-channel"], label: "Offer:", .choice([
                SettingsOption("stable", "Stable releases"),
                SettingsOption("beta", "Beta versions too"),
            ]))
        ),
    ])

    static let appearance = SettingsPane(title: "Appearance", symbol: "textformat.size", groups: [
        SettingsGroup(
            SettingsRow(["theme"], label: "Theme:", .theme,
                        explanation: "One that comes with Zutto, or a file in the themes folder beside the config. What you choose under Colors wins over it.")
        ),
        SettingsGroup(
            SettingsRow(["font-family"], label: "Font:", .font),
            SettingsRow(["font-size"], label: "Size:", .number(in: 1...300, unit: "pt")),
            SettingsRow(["font-thicken"], .toggle("Thicken text"),
                        explanation: "Draws text smoothed, a little bolder.")
        ),
        SettingsGroup(
            SettingsRow(["window-padding-x"], label: "Side padding:", .number(in: 0...500, unit: "pt")),
            SettingsRow(["window-padding-y"], label: "Top and bottom padding:", .number(in: 0...500, unit: "pt"),
                        explanation: "The space between the text and the edges of a pane.")
        ),
    ])

    static let colors = SettingsPane(title: "Colors", symbol: "paintpalette", groups: [
        SettingsGroup(
            SettingsRow(["background"], label: "Background:", .color),
            SettingsRow(["foreground"], label: "Text:", .color),
            SettingsRow(["cursor-color"], label: "Cursor:", .color),
            SettingsRow(["cursor-text"], label: "Text under the cursor:", .color),
            SettingsRow(["selection-background"], label: "Selection:", .color),
            SettingsRow(["selection-foreground"], label: "Selected text:", .color)
        ),
        SettingsGroup(
            SettingsRow(["palette"], label: "ANSI colors:", .palette,
                        explanation: "The colors programs use, the normal ones above the bright ones. Those you leave are the theme’s, or Zutto’s own for a light or a dark background.")
        ),
        SettingsGroup(
            SettingsRow(["unfocused-split-fill"], label: "Dim other panes with:", .color),
            SettingsRow(["unfocused-split-opacity"], label: "Other panes’ opacity:", .share(in: 0.15...1),
                        explanation: "100% does not dim them."),
            SettingsRow(["split-divider-color"], label: "Line between panes:", .color)
        ),
    ])

    static let sounds = SettingsPane(title: "Sounds", symbol: "speaker.wave.2", groups: [
        SettingsGroup(
            SettingsRow(["attention-sound"], label: "All alerts:", .sound(nil),
                        explanation: "For each reason that has no sound of its own below.")
        ),
        SettingsGroup(
            SettingsRow(["attention-sound-needs-input"], label: "Needs input:", .sound(.needsInput)),
            SettingsRow(["attention-sound-in-focused-tab"], .toggle("Also in the tab you are looking at")),
            SettingsRow(["attention-sound-finished"], label: "Finished:", .sound(.finished)),
            SettingsRow(["attention-sound-failed"], label: "Failed:", .sound(.failed))
        ),
    ])

    static let window = SettingsPane(title: "Window", symbol: "macwindow", groups: [
        SettingsGroup(
            SettingsRow(WindowSizeSide.allCases.map(\.key), label: "Size:", .windowSize,
                        explanation: "Otherwise the window opens as it was left. Changing this does not resize an open window.")
        ),
        SettingsGroup(
            SettingsRow(["macos-titlebar-style"], label: "Title bar:", .choice([
                SettingsOption("transparent", "Transparent"),
                SettingsOption("native", "Native"),
            ])),
            SettingsRow(["window-title"], label: "Title shows:", .choice([
                SettingsOption("tab", "Selected tab"),
                SettingsOption("workspace", "Workspace name"),
            ])),
            SettingsRow(["window-show-toolbar"], .toggle("Show toolbar"),
                        explanation: "With the buttons that hide the sidebar and add a workspace.")
        ),
        SettingsGroup(
            SettingsRow(["window-show-tab-bar"], label: "Tab bar:", .choice([
                SettingsOption("always", "Always"),
                SettingsOption("auto", "With more than one tab"),
                SettingsOption("never", "Never"),
            ])),
            SettingsRow(["tab-numbering"], .toggle("Number tabs without a name"),
                        explanation: "Otherwise such a tab shows its folder."),
            SettingsRow(["workspace-title"], label: "Unnamed workspaces show:", .choice([
                SettingsOption("tab", "First tab’s title"),
                SettingsOption("directory", "First tab’s folder"),
            ]))
        ),
        SettingsGroup(
            SettingsRow(["focus-follows-mouse"], label: "Split tabs:", .toggle("Focus the pane under the pointer"),
                        explanation: "Without a click, while the window has the keyboard.")
        ),
    ])

    static let terminal = SettingsPane(title: "Terminal", symbol: "terminal", groups: [
        SettingsGroup(
            SettingsRow(["macos-option-as-alt"], label: "Option sends Alt:", .choice([
                SettingsOption("true", "Both keys"),
                SettingsOption("left", "Left key"),
                SettingsOption("right", "Right key"),
                SettingsOption("false", "Neither"),
            ]), explanation: "A key that sends Alt types no special characters.")
        ),
        SettingsGroup(
            SettingsRow(["mouse-scroll-multiplier"], label: "Scrolling speed:", .scrollSpeeds)
        ),
        SettingsGroup(
            SettingsRow(["clipboard-read"], label: "Programs reading the clipboard:", .choice([
                SettingsOption("ask", "Ask"),
                SettingsOption("allow", "Allow"),
                SettingsOption("deny", "Deny"),
            ]), explanation: "Ask shows you first what the program would get."),
            SettingsRow(["clipboard-write"], label: "Programs writing the clipboard:", .choice([
                SettingsOption("allow", "Allow"),
                SettingsOption("ask", "Ask"),
                SettingsOption("deny", "Deny"),
            ]))
        ),
        SettingsGroup(
            SettingsRow(["remote-image-paste"], label: "Pasting:", .toggle("Send pasted and dropped images to tabs on other machines"),
                        explanation: "The image is copied there and its path pasted.")
        ),
        SettingsGroup(
            SettingsRow(["shell-integration"], label: "Tab names:", .toggle("Name a tab after the command that runs in it", on: "detect", off: "none"),
                        explanation: "In zsh, and in bash 4.4 or newer. Counts for tabs opened from now on.")
        ),
    ])

    /// The machines of `remotes.json`, which is a file of its own: none of it is a setting.
    static let machines = SettingsPane(title: "Machines", symbol: "server.rack", content: .machines)

    static let shortcuts = SettingsPane(title: "Shortcuts", symbol: "keyboard", content: .shortcuts)

    static let advanced = SettingsPane(title: "Advanced", symbol: "gearshape.2", groups: [
        SettingsGroup(
            SettingsRow(["metal-renderer"], label: "Experimental:", .toggle("Draw terminals on the GPU")),
            SettingsRow(["experimental-relay-compare"], .toggle("Compare repainted terminals with their sessions"),
                        explanation: "For finding faults: the log says whether the two agree.")
        ),
        SettingsGroup(
            SettingsRow([], label: "Config file:", .editConfigFile,
                        explanation: "Every setting here is a line in this file. After a change of your own, choose Zutto ▸ Reload Configuration.")
        ),
    ])
}
