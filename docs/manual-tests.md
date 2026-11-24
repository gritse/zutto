# Manual test cases

Run these in the real app, launched from Xcode. They cover what unit tests cannot: what
is on screen, keyboard and mouse behaviour, and real shell processes. Record each run in
the table at the bottom.

Conventions:

- "Shell count" means the number of shells the app is running. Check it from another terminal:
  ```bash
  pgrep -lP "$(pgrep -nx Hangar)" zsh
  ```
  `pgrep -nx Hangar` picks the newest Hangar process, which skips Xcode's preview host.
- Anything typed into a test terminal is harmless (`sleep`, `echo`, `top`). Nothing here
  needs test data or cleanup, except C-3, which says how to undo it.
- Drag-to-reorder cases need macOS 27. On earlier systems they do not apply.

## Launch

| ID  | Steps                          | Expected                                                                                              |
|-----|--------------------------------|-------------------------------------------------------------------------------------------------------|
| L-1 | Launch the app.                | One window: a sidebar with "Workspace 1" selected, a tab strip with one tab, and a terminal showing the shell prompt. |
| L-2 | Type `echo hi` without clicking anywhere first. | The text goes into the terminal: it has keyboard focus from the start.                 |
| L-3 | Check the shell count.         | Exactly 1.                                                                                            |
| L-4 | Compare the terminal with `~/.config/hangar/config`. | Font family and size, theme colors, and padding around the terminal match the config. |

## Sessions

A session is a tab's terminal and its shell. It has to keep running while the tab is not on screen.

| ID   | Steps                                                                                   | Expected                                                                                   |
|------|-----------------------------------------------------------------------------------------|--------------------------------------------------------------------------------------------|
| S-1  | In tab 1 run `top`. Open tab 2 (⌘T). Click tab 1.                                       | `top` is still running and updating. Nothing was restarted.                                |
| S-2  | With `top` running in workspace 1, add a second workspace, then select workspace 1 again. | `top` is still running.                                                                  |
| S-3  | In tab 1 run `sleep 5; echo done`. Switch to tab 2 at once, wait 10 seconds, switch back. | "done" is printed: output produced while the tab was hidden is there.                     |
| S-4  | Scroll back in a tab with a long history, switch away and back.                         | The scrollback is intact.                                                                  |
| S-5  | With two tabs open, type `exit` in the selected one.                                    | That tab closes. The neighboring tab is selected and has keyboard focus.                   |
| S-6  | Type `exit` in the only tab of a workspace.                                             | The workspace stays in the sidebar and shows "No Tabs" with a "New Tab" button.            |
| S-7  | Note the shell count. Close a tab with its "×".                                         | Shell count goes down by 1.                                                                |
| S-8  | Open a workspace with three tabs. Close the workspace from its context menu.            | Shell count goes down by 3.                                                                |
| S-9  | Open several tabs in several workspaces. Close the window (⇧⌘W or the red button).      | No shell of that window is left running.                                                   |
| S-10 | Open several tabs. Quit the app (⌘Q).                                                   | `pgrep -x Hangar` finds no app process, and no orphaned `zsh` from it remains.             |
| S-11 | Run `printf '\e]2;MT title\a'; sleep 5`.                                                | The tab shows "MT title" during the sleep. Before any title is reported, a tab shows its number. |
| S-12 | Press ⌘T and type at once.                                                              | The text goes into the new tab's terminal.                                                 |
| S-13 | Run `tput cols`, resize the window, run it again.                                       | The number changes with the window width.                                                  |
| S-14 | Resize the window while tab 2 is selected, then switch to tab 1 and run `tput cols`.    | Tab 1 reports the new width, not the one it had when it was last on screen.                |

## Workspaces

| ID  | Steps                                                         | Expected                                                                                     |
|-----|---------------------------------------------------------------|----------------------------------------------------------------------------------------------|
| W-1 | Click "+" in the toolbar next to the sidebar toggle.          | A workspace with the next number is added at the end and selected. It has one tab with a running shell. |
| W-2 | Click another workspace.                                      | The pane shows that workspace's tabs and terminal. The window title is the workspace's name. |
| W-3 | Right-click the selected workspace, choose "Close Workspace". | It is removed. The workspace that took its place is selected, or the last one.               |
| W-4 | Close an unselected workspace.                                | It is removed. The selection does not change.                                                |
| W-5 | Close every workspace.                                        | The pane shows "No Workspace Selected". The window stays open.                               |
| W-6 | Add workspaces after closing some.                            | Numbers are never reused: after closing "Workspace 2", the next new one is not "Workspace 2". |
| W-7 | Drag a workspace to another position (macOS 27).              | It moves there. The selection stays on the same workspace.                                   |
| W-8 | Click the sidebar toggle twice.                               | The sidebar hides, then shows. The terminal reflows to the new width each time.              |
| W-9 | Press ⌘N.                                                     | A second window opens with its own "Workspace 1". Changes in one window do not show in the other. |

## Tabs

| ID   | Steps                                                                  | Expected                                                                                  |
|------|------------------------------------------------------------------------|-------------------------------------------------------------------------------------------|
| T-1  | Click the "+" at the end of the tab strip. Then press ⌘T.              | Each adds a tab at the end and selects it.                                                |
| T-2  | Click an unselected tab.                                               | It becomes the selected tab and its terminal is shown.                                    |
| T-3  | Move the pointer over a tab.                                           | A round "×" appears at its leading edge. An unselected tab's title turns darker.          |
| T-4  | Move the pointer over the "×".                                         | It gets a round highlight.                                                                |
| T-5  | Click inside the round highlight but not on the lines of the "×".      | The tab closes.                                                                           |
| T-6  | Middle-click a tab.                                                    | The tab closes.                                                                           |
| T-7  | Right-click a tab, choose "Close Tab".                                 | The tab closes.                                                                           |
| T-8  | Press ⌘W with tabs open.                                               | The selected tab closes. The window stays open.                                           |
| T-9  | Press ⌘W in a workspace with no tabs.                                  | The window closes.                                                                        |
| T-10 | Press ⇧⌘W with tabs open.                                              | The window closes.                                                                        |
| T-11 | Close every workspace, then press ⌘T.                                  | A new workspace with one tab is created.                                                  |
| T-12 | Drag a tab to another position (macOS 27).                             | It moves there and the numbers follow the new order. The selection stays on the same tab. |
| T-13 | Give workspace 1 three tabs and select the second. Switch to workspace 2 and back. | Workspace 1 still has its three tabs with the second selected.                |
| T-14 | Open four tabs, select the last. Look at the strip in light and in dark mode. | Tabs share the full width equally. The selected tab is a lighter, raised capsule. A thin divider sits between two unselected neighbors and nowhere else. |
| T-15 | Check the File menu.                                                   | It has "New Tab ⌘T", "Close Tab ⌘W" and "Close Window ⇧⌘W".                               |

## Renaming

A tab shows the name the person gave it, or else the title its terminal reports, or else
its position number. A workspace shows the name the person gave it, or else "Workspace N".
Renaming happens in a small popover with one text field.

| ID   | Steps                                                                              | Expected                                                                                     |
|------|------------------------------------------------------------------------------------|----------------------------------------------------------------------------------------------|
| R-1  | Double-click a workspace in the sidebar.                                           | A popover opens next to the row, with a text field holding the current name. The field has keyboard focus. |
| R-2  | Type `Build server`, press Return.                                                 | The popover closes. The row shows "Build server", and so does the window title while that workspace is selected. |
| R-3  | After R-2, type `echo hi` without clicking anywhere.                               | The text goes into the terminal: the keyboard went back to it.                               |
| R-4  | Right-click a workspace, choose "Rename…".                                         | The same popover opens next to that row.                                                     |
| R-5  | Open a workspace's rename popover, change the text, press Escape.                  | The popover closes and the old name stays. The terminal has keyboard focus.                  |
| R-6  | Open a workspace's rename popover, change the text, click into the terminal.       | The popover closes and the old name stays: only Return keeps a name.                         |
| R-7  | Rename a workspace to nothing (delete all text, press Return).                     | It shows its default title, "Workspace N", again.                                            |
| R-8  | Rename a workspace, then add, close and drag other workspaces.                     | The renamed workspace keeps its name.                                                        |
| R-9  | Double-click a tab.                                                                | A popover opens below the tab with an empty text field that has keyboard focus. Its placeholder is what the tab showed. |
| R-10 | Type `Deploy`, press Return.                                                       | The popover closes, the tab shows "Deploy", and the terminal has keyboard focus.             |
| R-11 | Right-click a tab, choose "Rename…".                                               | The same popover opens below that tab.                                                       |
| R-12 | In a tab named "Deploy", run `printf '\e]2;MT title\a'; sleep 5`.                  | The tab keeps showing "Deploy": the person's name outranks the terminal's title.             |
| R-13 | Rename that tab to nothing.                                                        | It shows the terminal's title again, or its number if the terminal reported none.            |
| R-14 | Open four tabs, name the third one, then close the first and drag the others around. | The named tab keeps its name. Unnamed tabs without a terminal title renumber by position.  |
| R-15 | Click an unselected tab once.                                                      | It is selected at once, with no delay waiting for a second click.                            |
| R-16 | Double-click an unselected tab.                                                    | It is selected and its rename popover opens.                                                 |
| R-17 | Open a tab's rename popover, type something, press Escape.                         | The popover closes and the tab's label is unchanged.                                         |
| R-18 | Open a rename popover for one tab, then right-click another tab and choose "Rename…". | Only one popover is open, for the second tab.                                             |

## Closing while something is running

Closing a tab, a workspace or the window, or quitting the app, asks first when a shell
in it is running a process. With every shell idle, it happens at once.

| ID   | Steps                                                                              | Expected                                                                                     |
|------|------------------------------------------------------------------------------------|----------------------------------------------------------------------------------------------|
| K-1  | In a tab at an idle prompt, click the tab's "×".                                   | The tab closes at once, without a question.                                                  |
| K-2  | Run `sleep 300` in a tab. Click the tab's "×".                                     | An alert asks "Close This Tab?" and names `sleep` as running in it. The tab stays open.      |
| K-3  | In that alert, click "Cancel".                                                     | The alert goes away. The tab is still there and `sleep` is still running. The terminal has keyboard focus again. |
| K-4  | Click the "×" again, then click "Close".                                           | The tab closes and the shell count goes down by 1.                                           |
| K-5  | With `sleep 300` running, press ⌘W. Repeat with a middle click, and with the context menu's "Close Tab". | Each one shows the same alert.                                         |
| K-6  | Run `claude` (or `top`, `vim`) in a tab, then press ⌘W.                            | The alert names that program.                                                                |
| K-7  | Run `sleep 300 &` so the prompt returns, then press ⌘W.                            | The alert still asks and names `sleep`: a background job also ends with the tab.             |
| K-8  | With the alert open for a tab running `sleep 5`, wait for the sleep to finish, then click "Close". | The tab closes.                                                                  |
| K-9  | Run `sleep 3; exit` in a tab, press ⌘W at once, and leave the alert open.          | When the shell exits, the tab closes on its own and the alert goes away.                     |
| K-10 | Type `exit` in a tab.                                                              | The tab closes without a question.                                                           |
| K-11 | Right-click a workspace whose tabs are all idle, choose "Close Workspace".         | The workspace closes at once.                                                                |
| K-12 | In workspace 1 run `sleep 300` in one tab and `top` in another. In workspace 2 run `vim`. Right-click workspace 1, choose "Close Workspace". | An alert asks "Close This Workspace?" and names `sleep` and `top`, but not `vim`. |
| K-13 | In that alert click "Cancel", then repeat and click "Close".                       | Cancel keeps the workspace and its processes. Close removes it; the shell count drops by its number of tabs. |
| K-14 | With every shell idle, click the window's red close button. Reopen and press ⇧⌘W.  | The window closes at once both times.                                                        |
| K-15 | Run `sleep 300` in one tab. Click the window's red close button.                   | An alert asks "Close This Window?" and names `sleep`. The window stays open.                 |
| K-16 | Repeat K-15 with ⇧⌘W instead of the red button.                                    | The same alert.                                                                              |
| K-17 | In that alert click "Close".                                                       | The window closes and none of its shells is left running.                                    |
| K-18 | With every shell idle, press ⌘Q.                                                   | The app quits at once.                                                                       |
| K-19 | Open two windows. Run `sleep 300` in one and `top` in the other. Press ⌘Q.         | An alert asks "Quit Hangar?" and names both `sleep` and `top`. The app keeps running.        |
| K-20 | In that alert click "Cancel", then press ⌘Q again and click "Quit".                | Cancel leaves both windows and their processes. Quit ends the app; no `zsh` of it remains.   |
| K-21 | With `sleep 300` running, choose Quit from the app's Dock menu.                    | The same "Quit Hangar?" alert.                                                               |

## Config and appearance

| ID  | Steps                                                                                         | Expected                                                                                     |
|-----|-----------------------------------------------------------------------------------------------|----------------------------------------------------------------------------------------------|
| C-1 | Open several tabs. Switch the system between light and dark appearance.                       | Every terminal takes the theme of the new appearance, including tabs that were not on screen. The padding color follows. |
| C-2 | Change `font-size` in the config, then switch the system appearance.                          | Terminals use the new size. The config is read again only on an appearance change or in a new window. |
| C-3 | Quit the app. Rename `~/.config/hangar` to `~/.config/hangar.off`, launch.                    | The app runs with default font and colors. Rename the folder back afterwards.                |
| C-4 | Set `font-family` to a name that is not installed, switch the system appearance.              | Terminals fall back to the system monospaced font.                                           |
| C-5 | With `macos-option-as-alt = left`: type some words, press left Option+B. Then press right Option+B. | Left Option+B moves the cursor back a word. Right Option+B types the character your keyboard layout gives. |

## Unit tests

| ID  | Steps                          | Expected    |
|-----|--------------------------------|-------------|
| U-1 | Run all tests (⌘U in Xcode).   | All green.  |

Running the tests launches the real app as their host, so one real shell starts for a
moment. It ends with the test run.

## Known gaps

Not failures of these cases, but behaviour that is missing on purpose for now:

- A window closed by something other than its red button, ⇧⌘W or ⌘W, such as "Close" in
  the Dock's window list, does not ask about running processes.
- A workspace never takes a terminal's title. It shows the name you gave it, or "Workspace N".
- Sessions do not survive quitting the app.

## Results

| Run date | Section | Passed | Failed IDs | Notes |
|----------|---------|--------|------------|-------|
