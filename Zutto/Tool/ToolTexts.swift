//
//  ToolTexts.swift
//  Zutto
//

import Foundation

/// The longer texts `zutto` prints: its help and the config's. English, as the
/// settings reference is.
nonisolated enum ToolTexts {
    static let help = """
        zutto: configure Zutto, the terminal app, from a shell.

        Usage:
          zutto config --help              the config's format, then every setting
          zutto config reference [KEY...]  what settings take, their defaults and meaning
          zutto config path                the config file's path
          zutto config themes [TEXT]       the themes a config can name
          zutto config check [FILE]        the lines Zutto cannot use, by line number
          zutto config backup              copies the config to config.bak beside it
          zutto reload                     the running Zutto reads the config again
          zutto --version                  the version of Zutto this tool came with

        To change a setting: edit the file "zutto config path" names, run
        "zutto config check" until it says OK, then "zutto reload".

        """

    /// The config's path and format, then the whole reference.
    static func configHelp(folder: ConfigFolder) -> String {
        """
        The config: \(folder.config.path)
        Its folder is the one ZUTTO_HOME names when that is set, else ~/.config/zutto.
        There may be no file yet: then every setting has its default.

        Format: one setting a line, "key = value". A line starting with # is a comment.
        A setting given twice counts with its last line, but for those that repeat
        (keybind, palette, font-family), where every line counts in order. An empty
        value, or no line, means the default.

        Zutto writes a settings reference at the end of the file, from the line
          \(ConfigReference.marker)
        to the end. Nothing below that line is read: settings go above it.

        A theme is a file in \(folder.themes.path), or one that comes with
        Zutto: "zutto config themes" lists them. After an edit, "zutto config check",
        then "zutto reload". A setting the reference says is read when the window first
        opens takes effect at the next launch.

        Settings:

        """ + ConfigReference.plain(ConfigSetting.all)
    }
}
