//
//  ConfigSetting+Looks.swift
//  Zutto
//

// The settings of how the terminal looks and types, and of the keys, in the table of
// every setting (`ConfigSetting+All.swift`).

nonisolated extension ConfigSetting {
    static let looks: [ConfigSetting] = [
        ConfigSetting(key: "font-family", kind: .text("a font family name"), defaultValue: "the JetBrainsMono Nerd Font that comes with Zutto, then the system's monospaced font",
                      meaning: "The terminal's font. More lines are fallbacks: the first one installed is used. An empty value starts the list anew. This config's list replaces a theme's.",
                      repeats: true),
        ConfigSetting(key: "font-size", kind: .number(minimum: 1), defaultValue: "13",
                      meaning: "The size of the terminal's font, in points."),
        ConfigSetting(key: "font-thicken", kind: .bool, defaultValue: "true",
                      meaning: "Whether the terminal's text is drawn smoothed, which makes it look a little bolder."),
        ConfigSetting(key: "metal-renderer", kind: .bool, defaultValue: "false",
                      meaning: "Whether the terminal draws on the GPU, with SwiftTerm's experimental Metal renderer."),
        ConfigSetting(key: "theme", kind: .text("a theme's name, or light:NAME,dark:NAME"), defaultValue: "none",
                      meaning: "The colours: a file in the themes folder beside this config, or a theme that comes with Zutto. This config's colours win over it."),
        ConfigSetting(key: "background", kind: .color, defaultValue: "the system's text background",
                      meaning: "The terminal's background colour."),
        ConfigSetting(key: "foreground", kind: .color, defaultValue: "the system's text colour",
                      meaning: "The colour of the terminal's text."),
        ConfigSetting(key: "cursor-color", kind: .color, defaultValue: "the terminal's own",
                      meaning: "The colour of the cursor."),
        ConfigSetting(key: "cursor-text", kind: .color, defaultValue: "the terminal's own",
                      meaning: "The colour of the text under the cursor."),
        ConfigSetting(key: "selection-background", kind: .color, defaultValue: "the terminal's own",
                      meaning: "The background colour of selected text."),
        ConfigSetting(key: "selection-foreground", kind: .color, defaultValue: "the terminal's own",
                      meaning: "The colour of selected text."),
        ConfigSetting(key: "palette", kind: .paletteEntry, defaultValue: "Zutto's 16 colours for a light or a dark background, as the background is",
                      meaning: "One of the 16 ANSI colours. A line for each colour to change: the others keep the default, also under a theme that leaves them out.",
                      repeats: true),
        ConfigSetting(key: "window-padding-x", kind: .number(minimum: 0), defaultValue: "10",
                      meaning: "The space between the terminal's text and the left and right edges of its pane, in points."),
        ConfigSetting(key: "window-padding-y", kind: .number(minimum: 0), defaultValue: "10",
                      meaning: "The space between the terminal's text and the top and bottom edges of its pane, in points."),
        ConfigSetting(key: "macos-option-as-alt", kind: .choice(["true", "false", "left", "right"]), defaultValue: "true",
                      meaning: "Which Option keys send Alt, and do not type special characters: both, neither, the left or the right one."),
        ConfigSetting(key: "unfocused-split-opacity", kind: .number(minimum: 0), defaultValue: "0.7",
                      meaning: "How opaque a pane of a split tab is while another has the focus, from 0.15 to 1; 1 does not dim it. Ghostty's name and default."),
        ConfigSetting(key: "unfocused-split-fill", kind: .color, defaultValue: "the background",
                      meaning: "The colour a pane of a split tab is dimmed with while another has the focus. Ghostty's name."),
        ConfigSetting(key: "split-divider-color", kind: .color, defaultValue: "the background, a little darker",
                      meaning: "The colour of the line between the panes of a split tab. Ghostty's name."),
    ]

    static let keys: [ConfigSetting] = [
        ConfigSetting(key: "keybind", kind: .keybind, defaultValue: "Zutto's own keys",
                      meaning: "Puts an action on keys, taking the keys from what had them. Actions: "
                          + AppCommand.configNames.joined(separator: ", ")
                          + "; text:TEXT, esc:TEXT and csi:TEXT type into the shell; unbind frees the keys.",
                      repeats: true),
    ]
}
