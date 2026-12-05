# Keyboard shortcuts

The default keys of Hangar: the ones that run a command, and the ones that type into
the shell. All of them can be changed in `~/.config/hangar/config`.

Every command is also a menu item. The keys that type into the shell are not.

## Tabs

| Keys     | What it does                                            | Name in the config           |
| -------- | ------------------------------------------------------- | ---------------------------- |
| ⌘T       | New tab, in the directory of the selected tab           | `new_tab`                    |
| ⌘W       | Close the selected tab. With no tab left, quit the app  | `close_tab`                  |
| none     | Close every tab of the workspace but the selected one   | `close_tab:other`            |
| none     | Close the tabs after the selected one in the strip      | `close_tab:right`            |
| ⌘1 to ⌘8 | Select the tab at that position in the strip            | `goto_tab:1` to `goto_tab:8` |
| ⌘9       | Select the last tab                                     | `last_tab`                   |
| ⇧⌘]      | Select the next tab, wrapping around at the end         | `next_tab`                   |
| ⇧⌘[      | Select the previous tab, wrapping around at the start   | `previous_tab`               |
| ⌘K       | Clear the screen and the scrollback of the selected tab | `clear_screen`               |

## Tabs on the relay (experimental)

With `experimental-relay = true` in the config, a new tab's shell runs in a session of
its own, which outlives the app: quitting leaves it running, and the next launch shows
the tab as it is by then. The Window menu has two more commands for the selected tab.
They stay in the menu for as long as a tab is on the relay, also after the setting was
turned off, and are greyed out on a tab that is not on it, and on one whose session is
gone. Neither has a default key.

| Keys | What it does                                                                | Name in the config |
| ---- | --------------------------------------------------------------------------- | ------------------ |
| none | Give the tab a fresh terminal view, painted from what its shell has printed | `reattach_tab`     |
| none | Leave the tab without a terminal view until it is reattached. Its shell runs on | `detach_tab`   |

## Tabs on another machine

The Window menu has one more command while a workspace is on a machine from `remotes.json` (`remote-machines.md`). It has no default key. A tab on a machine is on the relay, so Reattach Tab and Detach Tab are there for it too.

| Keys | What it does                                                                | Name in the config |
| ---- | --------------------------------------------------------------------------- | ------------------ |
| none | Try the tab again, after it said that its session could not be started or reached, or that its connection was lost | `reconnect_tab` |

## Workspaces

| Keys | What it does                                                       | Name in the config   |
| ---- | ------------------------------------------------------------------ | -------------------- |
| ⌘N   | New workspace, with one tab in the home directory                  | `new_workspace`      |
| ⌥⌘W  | Close the selected workspace, asking first if something runs in it | `close_workspace`    |
| ⌥⌘↓  | Select the next workspace, wrapping around at the end              | `next_workspace`     |
| ⌥⌘↑  | Select the previous workspace, wrapping around at the start        | `previous_workspace` |

## Claude Code

| Keys | What it does                                                        | Name in the config       |
| ---- | ------------------------------------------------------------------- | ------------------------ |
| none | Show the Claude Code sessions that run elsewhere, to bring them over | `import_claude_sessions` |

## Window

| Keys | What it does                            | Name in the config |
| ---- | --------------------------------------- | ------------------ |
| ⌘B   | Hide or show the sidebar                | `toggle_sidebar`   |
| ⇧⌘W  | Close the window, which quits the app   | `close_window`     |
| ⇧⌘,  | Read the config file again and apply it | `reload_config`    |

⌘Q quits the app as in every Mac app. It is not a Hangar command and cannot be moved here.

## Finding text

| Keys | What it does                                                      | Name in the config         |
| ---- | ----------------------------------------------------------------- | -------------------------- |
| ⌘F   | Show the find bar of the selected tab, or go back to its field    | `start_search`             |
| ⌘G   | Go to the next match, starting over at the top after the last     | `navigate_search:next`     |
| ⇧⌘G  | Go to the previous match                                          | `navigate_search:previous` |
| ⌘E   | Search for the text that is selected in the terminal              | `search_selection`         |
| ⇧⌘F  | Hide the find bar                                                 | `end_search`               |

In the find bar's field, Return goes to the next match, ⇧Return to the previous one, and
Esc hides the bar. Those three belong to the field and are not commands.

## Editing the line in the shell

These keys type into the shell of the tab that has keyboard focus. They are the same as
Ghostty's on the Mac.

| Keys | What it does                    | What it sends      | Line in the config          |
| ---- | ------------------------------- | ------------------ | --------------------------- |
| ⌘⌫   | Delete the line                 | Ctrl+U             | `cmd+backspace=text:\x15`   |
| ⌘←   | Go to the start of the line     | Ctrl+A             | `cmd+left=text:\x01`        |
| ⌘→   | Go to the end of the line       | Ctrl+E             | `cmd+right=text:\x05`       |
| ⌥←   | Go back one word                | Esc, then `b`      | `alt+left=esc:b`            |
| ⌥→   | Go forward one word             | Esc, then `f`      | `alt+right=esc:f`           |

What each one does is up to the shell. The effects above are those of zsh and bash with
their usual key bindings.

## Changing a key

Add one `keybind` line per command to `~/.config/hangar/config`, in the form
`keys=command`. The form is the one Ghostty uses.

```
keybind = cmd+j=toggle_sidebar
keybind = ctrl+tab=next_tab
keybind = ctrl+shift+tab=previous_tab
keybind = cmd+b=unbind
```

- **Modifiers:** `cmd`, `shift`, `ctrl` and `alt`, joined to the key with `+`. `super` and
  `command` mean `cmd`, `control` means `ctrl`, and `opt` and `option` mean `alt`.
- **Keys:** a single character such as `k`, `1` or `]`, or a name: `up`, `down`, `left`,
  `right`, `tab`, `enter`, `escape`, `space`, `backspace`.
- **A command's key needs `cmd`, `ctrl` or `alt`.** A line without one of them is ignored,
  so that the config cannot take a key away that is typed into the shell.
- **A command has one key at a time.** Moving a command frees its old keys.
- **A key does one thing.** Giving a key to a command takes it from whatever had it. A
  command that loses its key is left without one until it gets another.
- **`unbind`** in place of a command takes the key away without giving it to anything.

## Making a key type into the shell

In place of a command, a `keybind` line can name text to send:

```
keybind = shift+enter=text:\n
keybind = ctrl+backspace=text:\x15
keybind = cmd+e=text:export FOO=bar\n
keybind = alt+backspace=esc:\x7f
keybind = cmd+backspace=unbind
```

- **`text:`** sends what follows it. **`esc:`** sends Esc first, and **`csi:`** sends Esc
  and `[` first.
- **Escapes:** `\n`, `\r`, `\t`, `\\`, `\'`, `\"`, `\xNN` for a byte in hex, and `\u{N}`
  for any character by its code.
- **Several keys can send the same text**, unlike commands.
- **Which keys:** any key with `cmd`, `ctrl` or `alt`, or a named key with `shift`, such
  as `shift+enter`. A character alone or with only `shift`, and any key with no modifier,
  is refused: the shell would never get that key.
- **A character key follows the keyboard layout.** `ctrl+k` means the key that types `k`
  in the layout that is active. Named keys, such as `backspace` and the arrows, do not
  depend on the layout.

A change takes effect when the config is read again: with ⇧⌘, (Reload Configuration in
the Hangar menu), at the next launch, or when the system switches between light and
dark. A line that cannot be read is
ignored, and named in the log (Console, subsystem `com.secfolder.Hangar`, category `Config`).
