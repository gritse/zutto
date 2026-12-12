//
//  ClaudeSkillText.swift
//  Zutto
//

/// The skill Zutto adds to Claude Code (`~/.claude/skills/zutto/SKILL.md`), which
/// lets Claude change Zutto's settings for the person. It stays small and the same
/// between versions: what a version's settings are, the skill leaves to `zutto`, the
/// app's tool, which prints them from the app's own table. It is the same for a debug
/// and a release build, so that two builds do not rewrite each other's.
///
/// English and outside the string catalog, as Claude Code reads it. Its frontmatter is
/// YAML, which Claude Code drops whole when it does not parse: a value with `: ` or ` #`
/// in it is quoted.
nonisolated enum ClaudeSkillText {
    /// The skill's name, its folder's and the one `/zutto` calls it by.
    static let name = "zutto"

    static let text = """
        ---
        name: zutto
        description: "Configure Zutto, the macOS terminal app: change, explain or fix its settings (font, theme, colours, keys, window, tabs, sounds, clipboard). Use when asked to configure or customise Zutto."
        allowed-tools: Bash(zutto *)
        ---

        # Configuring Zutto

        Zutto is a terminal app for the Mac with workspaces and tabs. All its settings are in
        one text file. This skill does not list them: `zutto`, the tool that comes with the
        app, knows the settings of the version that is installed.

        ## The tool

        Run `zutto config --help` first: it says where the config is, its format, and every
        setting with its values and default. If `zutto` is not found, run
        `"$ZUTTO_BIN_DIR/zutto"`, else `"$HOME/Library/Application Support/Zutto/bin/zutto"`.
        Run `zutto config themes [text]` before naming a theme.

        ## Steps

        1. If you were not told what to change, ask what the person would like to change.
        2. `zutto config path`, then read the file (there may be none yet).
        3. `zutto config backup` before the first edit (it fails when there is no file yet).
        4. Edit the file.
        5. `zutto config check` until it says OK.
        6. `zutto reload`. Exit status 3 means Zutto is not running: the change is read at
           its next launch.
        7. Say what changed, and which of the changed settings the reference says are read
           only when the window first opens.

        ## Rules

        - Edit only above the line
          `\(ConfigReference.marker)`:
          nothing below it is read.
        - Keep the person's comments and the order of their lines.
        - Change an existing line rather than add a second one, but for settings that
          repeat (keybind, palette, font-family). Delete a line to return to the default.
        - With no file yet, create it with only the lines needed.
        - Never touch `remotes.json` or other files in that folder unless asked.
        - Explain and ask before changing `background-sessions`, `clipboard-read` or
          `clipboard-write`.

        """
}
