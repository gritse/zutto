# Keyboard shortcuts

The default keys of every Hangar command. Each one is also a menu item, and each can be
moved to other keys in `~/.config/hangar/config`.

## Tabs

| Keys     | What it does                                           | Name in the config           |
| -------- | ------------------------------------------------------ | ---------------------------- |
| ⌘T       | New tab, in the directory of the selected tab          | `new_tab`                    |
| ⌘W       | Close the selected tab. With no tab left, quit the app | `close_tab`                  |
| ⌘1 to ⌘8 | Select the tab at that position in the strip           | `goto_tab:1` to `goto_tab:8` |
| ⌘9       | Select the last tab                                    | `last_tab`                   |
| ⇧⌘]      | Select the next tab, wrapping around at the end        | `next_tab`                   |
| ⇧⌘[      | Select the previous tab, wrapping around at the start  | `previous_tab`               |

## Workspaces

| Keys | What it does                                                       | Name in the config   |
| ---- | ------------------------------------------------------------------ | -------------------- |
| ⌘N   | New workspace, with one tab in the home directory                  | `new_workspace`      |
| ⌥⌘W  | Close the selected workspace, asking first if something runs in it | `close_workspace`    |
| ⌥⌘↓  | Select the next workspace, wrapping around at the end              | `next_workspace`     |
| ⌥⌘↑  | Select the previous workspace, wrapping around at the start        | `previous_workspace` |

## Window

| Keys | What it does                          | Name in the config |
| ---- | ------------------------------------- | ------------------ |
| ⌘B   | Hide or show the sidebar              | `toggle_sidebar`   |
| ⇧⌘W  | Close the window, which quits the app | `close_window`     |

⌘Q quits the app as in every Mac app. It is not a Hangar command and cannot be moved here.

## Changing a key

Add one `keybind` line per command to `~/.config/hangar/config`, in the form
`keys=command`. The form is the one Ghostty uses.

```
keybind = cmd+k=toggle_sidebar
keybind = ctrl+tab=next_tab
keybind = ctrl+shift+tab=previous_tab
keybind = cmd+b=unbind
```

- **Modifiers:** `cmd`, `shift`, `ctrl` and `alt`, joined to the key with `+`. `super` and
  `command` mean `cmd`, `control` means `ctrl`, and `opt` and `option` mean `alt`.
- **Keys:** a single character such as `k`, `1` or `]`, or a name: `up`, `down`, `left`,
  `right`, `tab`, `enter`, `escape`, `space`, `backspace`.
- **A key needs `cmd`, `ctrl` or `alt`.** A line without one of them is ignored, so that
  the config cannot take a key away that is typed into the shell.
- **A command has one key at a time.** Moving a command frees its old keys.
- **A key does one thing.** Giving a key to a command takes it from the command that had
  it, which is then left without a key until it gets another.
- **`unbind`** in place of a command takes the key away without giving it to anything.

A change takes effect the next time the app is launched, or when the system switches
between light and dark, which is when the config is read. A line that cannot be read is
ignored, and named in the log (Console, subsystem `com.secfolder.Hangar`, category `Config`).
