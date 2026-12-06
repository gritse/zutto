# Manual test cases

Run these in the real app, launched from Xcode. They cover what unit tests cannot: what
is on screen, keyboard and mouse behaviour, and real shell processes. Record each run in
the table at the bottom.

Conventions:

- "Shell count" means the number of shells the app is running. Check it from another terminal:
  ```bash
  pgrep -lP "$(pgrep -nf 'Hangar\.app/Contents/MacOS/Hangar( -|$)')" zsh
  ```
  The pattern finds the app alone: the process whose command line is the app's program
  with nothing after it, or with options that start with a dash, as Xcode starts it
  (`-NSDocumentRevisionsDebugMode YES`), and the newest of them, which skips Xcode's
  preview host. Since
  #79 Hangar's daemon (`Hangar daemon`) and every session (`…/Hangar session serve
  <socket>`) are processes named `Hangar` too. So `pgrep -x Hangar` finds all of them,
  and **`pkill -x Hangar` and `killall Hangar` end every session and the daemon: never
  use them.** To end the app alone from a terminal:
  `pkill -f 'Hangar\.app/Contents/MacOS/Hangar( -|$)'`.

  That line finds the shells of tabs whose terminal view runs them. The shell of a tab on
  the relay (see Relay) is not the app's child: it is the child of the tab's session,
  a process that outlives the app. On this Mac a session is Hangar's own program, started
  by Hangar's daemon as `Hangar session serve <socket>`, and the daemon's child (#79). A
  session from a build before that is `hangar-session serve <socket>`, with the parent
  1. So nothing is found under the app for such a tab. Count the sessions by their
  sockets, and look at each one's shell:
  ```bash
  pgrep -lf "session serve"                                   # every session, of either kind, with its socket
  pgrep -f "session serve ${TMPDIR}hangar-debug/" | wc -l     # this build's; "hangar/" for a release build
  pgrep -lP <pid of one session>                              # that session's shell
  ps -axo pid,ppid,command | grep '[H]angar'                  # the app, the daemon and the sessions, each with its parent
  ```
  One session for each tab on the relay, and one `zsh` under each. In a case about tabs
  on the relay, "shell count" means the second line: the number of sessions of the build
  under test. A debug build keeps its sockets in `$TMPDIR/hangar-debug/` and a release
  build in `$TMPDIR/hangar/`. The folder also holds `daemon`, the socket of the build's
  daemon, which is no session.
- The daemon is a launch agent the app registers the first time a session is started
  (Background sessions). It stays between cases, and between launches. Where it stands:
  `<the app>/Contents/MacOS/Hangar agent status`. To take it away, which the cases about
  a first session need: `<the app>/Contents/MacOS/Hangar agent unregister`. Never
  `sfltool resetbtm`, which resets every app's.
- Anything typed into a test terminal is harmless (`sleep`, `echo`, `top`). Nothing here
  needs test data or cleanup, except C-3, which says how to undo it.
- The app brings back the workspaces and tabs of the last launch. They are kept in
  `~/Library/Application Support/Hangar/layout.json`. Cases that start from "a fresh
  launch" mean a launch without that file: quit the app and move the file away first.
  Put it back afterwards if you want your own layout again.
- To keep your own layout and config out of a run altogether, run the "Hangar (scratch)"
  scheme. It keeps everything in `/tmp/hangar-scratch` (see Scratch folder). There, "a
  fresh launch" means: quit the app and remove that folder.
- With `experimental-relay = true`, quitting leaves the sessions of the tabs running,
  and removing the layout leaves them with nobody to find them. So "a fresh launch"
  with the setting on also means ending them first, after the quit and before the
  layout is removed:
  ```bash
  pkill -TERM -f "session serve ${TMPDIR}hangar-debug/"
  ```
  Afterwards the count above is 0, and `ls -A "${TMPDIR}hangar-debug/"` prints `daemon`
  alone, or nothing when the daemon is not registered. The path in the pattern keeps the
  sessions of a release build, and of your own Hangar, out of it, and the word `serve`
  keeps the daemon out. `pkill hangar-session` and `pkill -x Hangar` without it stay
  forbidden.
- A workspace is called after its first tab unless you named it (W-16 to W-21). Cases
  that say "Workspace 1" or "Workspace 2" for a workspace with tabs mean the first or the
  second workspace in the sidebar, which shows `~` or its tab's title. A workspace shows
  "Workspace N" only while it has no tabs.
- Drag-to-reorder cases need macOS 27. On earlier systems they do not apply.

## Launch

| ID  | Steps                          | Expected                                                                                              |
|-----|--------------------------------|-------------------------------------------------------------------------------------------------------|
| L-1 | Do a fresh launch.             | One window: a sidebar with one workspace selected, called `~` after its tab, and a terminal showing the shell prompt. With one tab there is no tab strip. |
| L-2 | Type `echo hi` without clicking anywhere first. | The text goes into the terminal: it has keyboard focus from the start.                 |
| L-3 | Check the shell count.         | Exactly 1.                                                                                            |
| L-4 | Compare the terminal with `~/.config/hangar/config`. | Font family and size, theme colors, and padding around the terminal match the config. |

## Restoring

Quitting and launching again brings back the layout: the workspaces and their tabs. Each
tab comes back with a new shell; what was running in it and what was on screen do not.
The exception is a Claude Code session, which is resumed in its tab (A-42 to A-52).

That is so for tabs on the old view, which is every tab unless the config says
`experimental-relay = true`. With the setting, a tab runs in a session that outlives
the app, and comes back as it is by then: its shell, what runs in it, its screen and
its scrollback (X-100 to X-124). Run P-1, P-2, S-9, S-10, the K-cases on quitting and
A-42 to A-52 once without the setting, where they hold as written, and once with it:
the tabs then come back as they were and not with fresh prompts, "Quit Hangar?" does
not name what runs in a tab on the relay, the shell count after a quit is what it was
before it, and A-42 types nothing when the tab's session is still there.

| ID   | Steps                                                                                   | Expected                                                                                   |
|------|-----------------------------------------------------------------------------------------|--------------------------------------------------------------------------------------------|
| P-1  | Open three workspaces with two, one and three tabs. Quit with ⌘Q, launch.               | The same three workspaces in the same order, each with the same number of tabs. Every tab shows a fresh prompt. |
| P-2  | Check the shell count after that launch.                                                | Exactly 6: one per restored tab, including the tabs that are not on screen.                |
| P-3  | Rename a workspace and a tab (see Renaming). Quit, launch.                              | Both names are back. Unnamed workspaces are called after their first tabs again.           |
| P-4  | Select the second workspace and, in it, a tab that is not the last. Quit, launch.       | That workspace and that tab are selected, and its terminal has keyboard focus.             |
| P-5  | Drag a workspace and a tab to new positions (macOS 27). Quit, launch.                   | Both are where they were dragged to.                                                       |
| P-6  | Close a tab and a workspace. Quit, launch.                                              | Neither comes back.                                                                        |
| P-7  | With several tabs open, close the window with its red button instead of ⌘Q. Launch.     | Everything comes back, the same as after ⌘Q.                                               |
| P-8  | Run `sleep 300` in two tabs. Press ⌘Q and click "Quit". Launch.                         | Both tabs come back, at a prompt. Quitting did not count as closing them.                  |
| P-9  | Type `exit` in a tab. Quit, launch.                                                     | That tab does not come back: ending its shell closed it.                                   |
| P-10 | With `workspace-close-on-last-tab = false`, open three workspaces and close the tabs of all three, so that they read "Workspace 1" to "Workspace 3". Close "Workspace 2". Quit, launch, click "+" and close the new workspace's tab. | The new workspace is "Workspace 2": the lowest free number, after a relaunch too. |
| P-11 | Open several tabs, wait two seconds, then stop the app from Xcode (⌘.) instead of quitting. Launch. | Everything comes back: the layout is saved a second after it changes, not only on quit. A change made in the last second before the app was stopped may be missing. |
| P-12 | Select a restored tab that was not on screen at launch.                                 | It shows one clean prompt at the full width, with no stray characters above it.            |
| P-13 | Close every workspace. Quit, launch.                                                    | One new workspace with one tab. With its tab closed it reads "Workspace 1".                |
| P-14 | Quit. Replace the contents of `layout.json` with `broken`, launch.                      | The app starts with "Workspace 1". The broken file is now `layout.unreadable.json` next to it. |
| P-16 | Quit. Change `"version" : 1` in `layout.json` to `99`, launch, add tabs, quit.           | The app starts with "Workspace 1" and saves nothing: `layout.json` is exactly as it was, and there is no `layout.unreadable.json`. Change the version back afterwards. |
| P-15 | Quit. Move `layout.json` elsewhere and put a symbolic link to it in its place. Launch, open a tab, quit. | The layout came back. `layout.json` is still a link, and the file it points to holds the new tab. |
| P-17 | Watch `layout.json` (`while :; do stat -f %Sm -t %T layout.json; sleep 0.2; done`). Press ⌘T five times in a row, then leave the app alone. | The file is written once, about a second after the last tab, and holds all five tabs. It is not written once per tab. |
| P-18 | Still watching, switch between two tabs twice a second for ten seconds.                 | The file is written about every five seconds while the switching goes on, and once more a second after it stops. |
| P-19 | Press ⌘T and ⌘Q right after it. Launch.                                                 | The file was written at the quit, without the second's wait. The new tab is back.          |

### Working directories

A restored tab starts its shell in the directory its last shell was in. The app asks
the system where a shell is shortly after Return is pressed in it, where every shell is
whenever it saves the layout, and once more at quit.

| ID   | Steps                                                                                   | Expected                                                                                   |
|------|-----------------------------------------------------------------------------------------|--------------------------------------------------------------------------------------------|
| D-1  | In two tabs, `cd` into two different folders. Quit with ⌘Q, launch.                     | Each tab's prompt is in the folder it was left in (`pwd` shows it).                        |
| D-2  | `cd /tmp` in a tab. Quit, launch, run `pwd`.                                            | `/private/tmp`: the path comes back with its links resolved.                               |
| D-3  | `cd` into a folder whose name has spaces and non-ASCII letters. Quit, launch.           | The tab is in that folder.                                                                 |
| D-4  | `mkdir ~/hangar-gone && cd ~/hangar-gone`. Quit, remove the folder from another terminal, launch. | The tab starts in the home directory. Nothing else is different.                 |
| D-5  | `cd /tmp` in a tab, open a new tab with ⌘T, then quit and launch.                      | Both tabs come back in `/private/tmp`: the new tab's directory is saved from the start.     |
| D-6  | `cd` into a project folder and run `claude`. Ask it to work in a subfolder. Press ⌘Q and click "Quit". Launch. | The tab is in the folder `claude` was started in, not in the subfolder. |
| D-7  | `cd` into a folder and run `ssh` to another machine. `cd` somewhere there. Quit, launch. | A local shell in the local folder `ssh` was started from. The remote folder is not known.  |
| D-8  | `cd /tmp`, run `zsh` to start a shell inside the shell, `cd /usr` in it. Quit, launch.  | The tab is in `/private/tmp`: the directory of the tab's own shell, not of the inner one.  |
| D-9  | `cd` into a folder, then open another tab (so the layout is saved). Stop the app from Xcode (⌘.). Launch. | The first tab is in that folder: the directory was saved with the layout. |
| D-10 | `cd` into a folder, press Return, and do nothing else for a second. Stop the app from Xcode (⌘.). Launch. | The tab is in that folder: the directory is checked shortly after Return and saved.        |
| D-11 | `cd` into a folder on a network share. Quit, disconnect from the share's network, launch. | The window appears at once. Within about a second that tab shows a prompt in the home directory. |

### New tabs

A new tab starts its shell where the shell of the workspace's selected tab is.

| ID   | Steps                                                                                   | Expected                                                                                   |
|------|-----------------------------------------------------------------------------------------|--------------------------------------------------------------------------------------------|
| N-1  | `cd` into a folder. Press ⌘T.                                                           | The new tab's prompt is in that folder.                                                    |
| N-2  | Repeat N-1 with the "+" in the tab strip, and with File > New Tab.                      | The same, each time.                                                                       |
| N-3  | With two tabs in different folders, select the first one and press ⌘T.                  | The new tab is in the first tab's folder, not in the folder of the tab next to it.         |
| N-4  | `cd` into a folder and press ⌘T at once, without doing anything else first.             | The new tab is in that folder: the directory is asked at that moment, not taken from the last save. |
| N-5  | Click "+" in the toolbar to add a workspace while a tab is in some folder.              | The new workspace's tab starts in the home directory.                                      |
| N-6  | Close every tab of a workspace, then click "New Tab" in the empty pane.                 | The tab starts in the home directory.                                                      |
| N-7  | `cd` into a project folder, run `claude`, and press ⌘T while it runs.                   | The new tab is in the folder `claude` was started in.                                      |
| N-8  | `mkdir ~/hangar-gone && cd ~/hangar-gone && rmdir ~/hangar-gone`, then press ⌘T.        | The new tab starts in the home directory.                                                  |

## Sessions

A session is a tab's terminal and its shell. It has to keep running while the tab is not on screen.

| ID   | Steps                                                                                   | Expected                                                                                   |
|------|-----------------------------------------------------------------------------------------|--------------------------------------------------------------------------------------------|
| S-1  | In tab 1 run `top`. Open tab 2 (⌘T). Click tab 1.                                       | `top` is still running and updating. Nothing was restarted.                                |
| S-2  | With `top` running in workspace 1, add a second workspace, then select workspace 1 again. | `top` is still running.                                                                  |
| S-3  | In tab 1 run `sleep 5; echo done`. Switch to tab 2 at once, wait 10 seconds, switch back. | "done" is printed: output produced while the tab was hidden is there.                     |
| S-4  | Scroll back in a tab with a long history, switch away and back.                         | The scrollback is intact.                                                                  |
| S-5  | With two tabs open, type `exit` in the selected one.                                    | That tab closes. The neighboring tab is selected and has keyboard focus.                   |
| S-6  | Type `exit` in the only tab of the only workspace. Then, with two workspaces, type `exit` in the only tab of one. | The only workspace stays in the sidebar and shows "No Tabs" with a "New Tab" button. Among others, the workspace closes with its tab and its neighbour is selected (W-12). |
| S-7  | Note the shell count. Close a tab with its "×".                                         | Shell count goes down by 1.                                                                |
| S-8  | Open a workspace with three tabs. Close the workspace from its context menu.            | Shell count goes down by 3.                                                                |
| S-9  | Open several tabs in several workspaces. Close the window (⇧⌘W or the red button).      | The app quits. No shell of it is left running.                                             |
| S-10 | Open several tabs. Quit the app (⌘Q).                                                   | `pgrep -f 'Hangar\.app/Contents/MacOS/Hangar( -\|$)'` finds no app process, and no orphaned `zsh` from it remains. (`pgrep -x Hangar` would also find Hangar's daemon and the sessions of tabs on the relay, which stay: see the conventions.) |
| S-11 | Run `printf '\e]2;MT title\a'; sleep 5`.                                                | The tab shows "MT title" during the sleep. Before any title is reported, a tab shows the directory of its shell. |
| S-12 | Press ⌘T and type at once.                                                              | The text goes into the new tab's terminal.                                                 |
| S-13 | Run `tput cols`, resize the window, run it again.                                       | The number changes with the window width.                                                  |
| S-14 | Resize the window while tab 2 is selected, then switch to tab 1 and run `tput cols`.    | Tab 1 reports the new width, not the one it had when it was last on screen.                |
| S-15 | In a new tab run `echo $SHELL $TERM_PROGRAM $TERM_PROGRAM_VERSION`, then `env \| grep -c .`. | Your login shell (`/bin/zsh`), `Hangar` and the app's version. The count is dozens, not seven: `PATH`, `TMPDIR` and `SSH_AUTH_SOCK` are there. |
| S-16 | Start `herdr` in a tab and open a pane.                                                  | The pane runs your login shell with its prompt and aliases, not `/bin/sh`.                 |
| S-17 | Run `tccutil reset Microphone com.secfolder.Hangar` (with `.debug` at the end for a debug build), then use voice input in Claude Code in a tab, or run any program there that asks for the microphone. | macOS asks whether "Hangar" may use the microphone, with the text "A program running in Hangar would like to use your microphone." After "Allow", voice input works, and Hangar is listed in System Settings ▸ Privacy & Security ▸ Microphone. |

## Workspaces

| ID  | Steps                                                         | Expected                                                                                     |
|-----|---------------------------------------------------------------|----------------------------------------------------------------------------------------------|
| W-1 | Click the "+" at the bottom of the sidebar. With `window-show-toolbar = true`, click the "+" in the toolbar instead (G-25). | A workspace with the lowest number no open workspace has is added at the end and selected. It has one tab with a running shell. |
| W-2 | Click another workspace.                                      | The pane shows that workspace's tabs and terminal. The window title reads what its selected tab shows. |
| W-3 | Right-click the selected workspace, choose "Close Workspace". | It is removed. The workspace that took its place is selected, or the last one.               |
| W-4 | Close an unselected workspace.                                | It is removed. The selection does not change.                                                |
| W-5 | Close every workspace.                                        | The pane shows "No Workspace Selected". The window stays open.                               |
| W-6 | With `workspace-close-on-last-tab = false`, open three workspaces and close their tabs, so that they read "Workspace 1" to "Workspace 3". Close "Workspace 2", then add two workspaces and close their tabs. | The first new one is "Workspace 2", the second "Workspace 4". After closing every workspace, the next one is "Workspace 1" again. |
| W-10 | In the state of W-6, rename "Workspace 1" to `Notes`, add a workspace and close its tab, then clear the name of `Notes`. | The new workspace is "Workspace 2", and the cleared one shows "Workspace 1": no two workspaces get the same number. |
| W-7 | Drag a workspace to another position (macOS 27).              | It moves there. The selection stays on the same workspace.                                   |
| W-8 | Choose View > Toggle Sidebar twice. With `window-show-toolbar = true`, also click the sidebar toggle in the toolbar twice. | The sidebar hides, then shows. The terminal reflows to the new width each time.              |
| W-9 | Open the File menu.                                           | There is no "New Window" item: the app has one window. ⌘N adds a workspace instead (B-5).    |
| W-12 | With two workspaces of one tab each, close the selected workspace's tab: with ⌘W, with its "×", from its context menu, and by typing `exit`. | Each time the workspace closes with its last tab, and its neighbour is selected, as when a workspace is closed. |
| W-13 | Close every workspace but one, then close its last tab.       | The workspace stays in the sidebar with "No Tabs". The window and the app stay open.         |
| W-14 | Add `workspace-close-on-last-tab = false`, press ⇧⌘,. With two workspaces, close the last tab of one. Then press ⌘W in it. | The workspace stays, with "No Tabs". ⌘W then closes that workspace, not the app. |
| W-15 | With two workspaces, run `sleep 300` in the only tab of one and press ⌘W. Click "Close". | One question, "Close This Tab?". The tab and its workspace close, with no second question. |
| W-16 | Do a fresh launch. In the tab run `cd /tmp`.                  | The workspace is called `~`, then `/tmp` (macOS may say `/private/tmp`): what its first tab shows in the tab strip. A name too long for the sidebar loses its start, not its end. |
| W-17 | Run `printf '\e]2;Deploy\a'; sleep 30` in the first tab. Then rename that tab to `Logs`. | The workspace is called "Deploy" during the sleep, and "Logs" once the tab is renamed. |
| W-18 | Open a second tab, name it `Second`, and drag it in front of the first (macOS 27). | The workspace is now called "Second": its name follows the tab at the front.               |
| W-19 | Double-click the workspace.                                   | The rename field is empty and shows the automatic name in grey. Type `Server`, press Return: the workspace is "Server" whatever its tabs are called. Clear the field and press Return: it follows its first tab again. |
| W-20 | Add `workspace-title = directory`, press ⇧⌘,. In the first tab run `cd ~/Library/Caches`, then `cd`. | The workspace is called "Caches", then `~`: the last part of the directory, whatever the tab's title is. |
| W-21 | Add `window-title = workspace`, press ⇧⌘,.                    | The title bar reads the same name as the selected workspace's row in the sidebar.            |
| W-22 | With `tab-numbering = true`, look at a workspace whose first tab has no name and no title. | The tab shows "1"; the workspace shows the tab's directory, never "1".                       |
| W-23 | Run `claude` in the first tab of a workspace and give it a task. Watch the sidebar. | The workspace takes Claude Code's title and changes with it a few times, without flickering. |
| W-24 | Right-click a workspace.                                      | The menu has "Rename…", "Change Icon…" and "Close Workspace".                                |
| W-25 | Choose "Change Icon…".                                        | A popover opens beside the row: a grid of 40 symbols, a row with "none" and eight colours, and "Default". |
| W-26 | Click the hammer, then orange.                                | The row's icon is an orange hammer at once, and every symbol in the grid turns orange. The popover stays open until you click outside it. |
| W-27 | Click "Default".                                              | The row has the terminal icon in the sidebar's colour again.                                 |
| W-28 | Choose a colour and no symbol.                                | The terminal icon takes that colour.                                                         |
| W-29 | Give a workspace an icon and a colour. Quit, launch.          | Both are back.                                                                               |
| W-30 | Run `claude` in a workspace with the default icon, and in one with a chosen icon. | The first shows the Claude logo in its own colours, whatever colour was chosen. The second keeps its icon. Both have the dot on the corner that says what Claude is doing. |
| W-11 | Move the pointer over a workspace's row. Then middle-click the row, once on its name and once at the edge of its highlight. | No "×" appears on the row. Each middle click closes a workspace, as "Close Workspace" in the context menu does. |
| W-31 | With two workspaces, type in the terminal, then click each of these and type again after each: the empty space below the rows, the row that is selected already, the other row, a machine's header and the arrow on it (with a machine listed). Then double-click a row, rename it, and press Return. | After every click what is typed goes to the terminal of the workspace in front: the sidebar never takes the keyboard, and its selected row is never drawn in the accent colour. The rename field takes the keyboard while it is open, and the terminal has it again afterwards. The arrow keys never move the sidebar's selection. |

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
| T-9  | Press ⌘W in the only workspace, with no tabs in it.                    | The app quits. With other workspaces open, ⌘W closes the empty workspace instead (W-14).  |
| T-10 | Press ⇧⌘W with tabs open and every shell idle.                         | The app quits.                                                                            |
| T-11 | Close every workspace, then press ⌘T.                                  | A new workspace with one tab is created.                                                  |
| T-12 | Drag a tab to another position (macOS 27).                             | It moves there. With `tab-numbering = true`, the numbers follow the new order. The selection stays on the same tab. |
| T-13 | Give workspace 1 three tabs and select the second. Switch to workspace 2 and back. | Workspace 1 still has its three tabs with the second selected.                |
| T-14 | Open four tabs, select the last. Look at the strip in light and in dark mode. | Tabs share the full width equally, as long as each gets at least 120 points (T-30). The selected tab is a lighter, raised capsule. A thin divider sits between two unselected neighbors and nowhere else. |
| T-15 | Check the File menu.                                                   | It has "New Tab ⌘T", "New Workspace ⌘N", "Close Tab ⌘W", "Close Other Tabs", "Close Tabs to the Right", "Close Workspace ⌥⌘W" and "Close Window ⇧⌘W".|
| T-16 | Look at the "+" at the end of the tab strip, in light and in dark mode. | A glass circle as tall as the strip, like the "+" beside Finder's tab bar. It reacts when the pointer presses it. |
| T-17 | Open four tabs and look at their trailing edges.                       | Each tab shows the keys that select it: ⌘1 to ⌘4. The hint is as bright as the tab's label. |
| T-18 | Open ten tabs.                                                         | Tabs 1 to 8 show ⌘1 to ⌘8, the ninth shows nothing, and the last shows ⌘9.                 |
| T-19 | Move the pointer over a tab with a hint.                               | The close button appears at the leading edge; the hint stays at the trailing edge.          |
| T-20 | Add `keybind = ctrl+2=goto_tab:2` to the config and press ⇧⌘,.         | The second tab shows ⌃2. With `keybind = cmd+2=unbind` instead, it shows no hint.           |
| T-21 | Make the window narrow with many tabs open, and give one tab a long name. | A tab too narrow for its whole label and its hint shows the label alone. Hints and labels never overlap. |
| T-22 | With three tabs, select the third. Click an unselected tab just above and just below its label, in the strip's grey bar, and at its corner. | Each click selects that tab: the whole of its slot in the bar takes clicks, not only the capsule drawn when selected. |
| T-23 | Click in the thin gap between two unselected tabs.                     | One of the two is selected. No click on the bar is lost.                                  |
| T-24 | Open four tabs. Right-click the second.                                | The menu has "Rename…", "Close Tab", "Close Other Tabs" and "Close Tabs to the Right".    |
| T-25 | Choose "Close Tabs to the Right" there, with the first tab selected.   | Tabs 3 and 4 close. The second tab, the one clicked, is selected.                         |
| T-26 | Open four tabs, right-click the third and choose "Close Other Tabs".   | Only that tab is left, and it is selected.                                                |
| T-27 | Right-click the last tab, and the only tab of a workspace.             | "Close Tabs to the Right" is greyed out on the last tab; both items are on an only tab.   |
| T-28 | Look at the File menu with the last tab selected, then with the first, then with one tab. | "Close Other Tabs" and "Close Tabs to the Right" are below "Close Tab", without keys. The second is greyed out on the last tab, both with one tab. |
| T-29 | Add `keybind = cmd+shift+o=close_tab:other` to the config and press ⇧⌘,. Open three tabs and press ⇧⌘O. | The other two tabs close. The File menu shows ⇧⌘O beside "Close Other Tabs". |
| T-30 | Open 30 tabs.                                                          | No tab is narrower than 120 points: room for its dot, about ten characters and the close button. The strip holds as many as fit, and the selected tab, the last one, is in view. |
| T-31 | With 30 tabs, scroll sideways over the strip with two fingers, or with Shift and the wheel. | The strip scrolls. It shows no scroll bar, and its ends stay round.                       |
| T-32 | With 30 tabs, press ⌘1, ⌘5 and ⌘9, then ⇧⌘] and ⇧⌘[ a few times.      | Each time the strip scrolls just far enough to show the whole selected tab.               |
| T-33 | With the strip scrolled to its start, press ⌘T. Then close the tab at the end with ⌘W. | The strip scrolls to the new tab at the end. After the close, the new last tab is selected and in view. |
| T-34 | With 30 tabs, click a tab, middle-click another, and drag a third to another place (macOS 27). | The click selects, the middle click closes, and the drag moves the tab, as with a strip that does not scroll. |
| T-35 | With many tabs and the last one selected, make the window narrower.    | The selected tab stays in view.                                                           |
| T-36 | Run `cd /tmp` in a tab, or any directory with a longer path, and open two more tabs from it, so that three tabs show the same label. Make the window slowly narrower and wider. | The three tabs show or hide their hints together: at no width does tab 1 show ⌘1 while tabs 2 and 3, as wide and with the same label, show none. |
| T-37 | Open 11 tabs in a window about 1055 points wide.                       | The tabs are 120 points wide and the strip scrolls. Tabs 1 to 8 all show their hints.     |

### Moving a tab to another workspace (macOS 27)

Start each case from a fresh launch: press ⌘N to add "Workspace 2", run `echo two` in it, and press ⌥⌘↑ to go back to "Workspace 1". "Drag a tab onto Workspace 2" means: press on the tab in the strip, move the pointer onto Workspace 2's row in the sidebar, and let go there. The tab strip shows only with two tabs or more unless the case adds `window-show-tab-bar = always`.

| ID   | Steps                                                                  | Expected                                                                                  |
|------|------------------------------------------------------------------------|-------------------------------------------------------------------------------------------|
| T-38 | Press ⌘T. In tab 2 run `cd /tmp && for i in $(seq 1000); do echo tick $i; sleep 1; done`. Note the shell count. Press ⌘1, then drag tab 2 onto Workspace 2. Wait 5 seconds, select Workspace 2 and press ⌘2. | The window stays on Workspace 1, which now has tab 1 only. Workspace 2 still has its own tab selected; the moved tab is the last in its strip, labelled `/private/tmp`. In it the command line and the earlier ticks are still in the scrollback and the ticks have gone on counting while it was away, without a gap or a restart at 1. The shell count is the same as before the drag. Press ⌃C and run `pwd`: `/tmp`. |
| T-39 | Press ⌘T. Press on tab 2 and drag it slowly, without letting go: onto Workspace 2's row at its right end, then across the row over its empty right part, its label and its icon to its left end, then off the row. Then over Workspace 1's row, then onto the terminal, and let go there. | From the moment the pointer is on Workspace 2's row until it leaves it, the sidebar shows its own drop highlight on the whole row, as on a selected row: the accent colour, with the label white and semibold. It is the same everywhere on the row, over the empty part, the label and the icon alike, with no gap and no change of shape, weight or colour on the way. The highlight goes when the pointer leaves the row, and does not stay behind after the drop. Over Workspace 1's row, the one the window shows, the row looks the same as before the drag. Letting go there, or over the terminal, changes nothing: both tabs stay in Workspace 1 where they were, in the same order, and nothing is moved to Workspace 2. |
| T-40 | Press ⌘T twice, so that Workspace 1 has three tabs, and press ⌘1. Drag tab 3 onto Workspace 2. | Tab 1 stays selected and on screen in Workspace 1, which now shows tabs 1 and 2 with ⌘1 and ⌘2. |
| T-41 | Press ⌘T twice and press ⌘2. Drag tab 2, the selected one, onto Workspace 2. Then type `echo focus` without clicking anywhere. | Workspace 1 now has two tabs, and the one that was tab 3 is selected and on screen. `echo focus` appears in its terminal: it has the keyboard. |
| T-42 | Add `workspace-close-on-last-tab = false` to the config, press ⇧⌘,. Select Workspace 2 and press ⌘W, so that it reads "Workspace 2" with "No Tabs". Press ⌥⌘↑, press ⌘T and run `echo moved` in tab 2. Drag tab 2 onto Workspace 2, then select Workspace 2. | Workspace 2 shows the moved tab, selected, with `echo moved` and its output on screen. Its row is called after that tab again. Remove the config line afterwards. |
| T-43 | Add `window-show-tab-bar = always` to the config, press ⇧⌘,. In Workspace 1's only tab run `for i in $(seq 1000); do echo tick $i; sleep 1; done`. Drag that tab onto Workspace 2. | Workspace 1 closes: its row is gone from the sidebar. The window shows Workspace 2, whose own tab is still selected; its second tab is the moved one, still counting. The shell count is unchanged. |
| T-44 | As T-43, but with `workspace-close-on-last-tab = false` added too (press ⇧⌘, after both lines). | Workspace 1 stays, selected, reading "Workspace 1" with "No Tabs". Workspace 2 has the moved tab at the end, still counting. Remove both config lines afterwards. |
| T-45 | Press ⌘T. In tab 2 run `seq 1 50`, press ⌘F and type `4`, so that a match is selected. Drag tab 2 onto Workspace 2. Select Workspace 2, press ⌘2. Then press ⌘F and type `4`. | The moved tab shows no find bar, and no match is selected in its terminal. ⌘F opens an empty find bar, and typing `4` finds matches as usual. |
| T-46 | Press ⌘T. In tab 2 run `sleep 3; printf '\e]7501;state=blocked:app=test\a'; sleep 120` and press ⌘1 at once. Wait for the sound, then drag tab 2 onto Workspace 2. Select Workspace 2 and the moved tab. Press Return, then ⌃C, then Return at the prompt. | Before the drag, tab 2 has an orange dot, and Workspace 1's row an orange dot on its icon and a gray "1". After the drop Workspace 1's row has neither, and Workspace 2's row has both. No sound plays at the drop. The moved tab's dot is orange and stays orange while it is in front and while `sleep` runs, also after Return, and still after ⌃C has brought the prompt back. Return at the prompt takes the dots and the "1" away within a second, as in A-9. |
| T-47 | Press ⌘T. In tab 2 run `sleep 3; printf '\e]7501;state=done:app=test\a'; sleep 120` and press ⌘1 at once. When tab 2's dot turns green, drag tab 2 onto Workspace 2. Select Workspace 2, then the moved tab. | After the drop the green dot is on Workspace 2's icon and on the moved tab. Selecting the tab turns both into gray rings. |
| T-48 | Press ⌘T twice. Drag tab 3 within the strip and let go in front of tab 1. | The tabs are reordered as with T-12: the dragged tab is now first. No workspace in the sidebar changes and nothing moves to Workspace 2. |
| T-49 | Drag Workspace 2's row above Workspace 1's row in the sidebar. | The workspaces swap places, as with W-7. The selection stays on Workspace 1 and both keep their tabs. |
| T-50 | Press ⌘T. In tab 2 run `cd /tmp`, rename the tab `Moved` (double-click it, type, Return). Drag it onto Workspace 2. Wait 2 seconds, quit with ⌘Q and launch again (the same layout). Select Workspace 2 and its second tab, and run `pwd`. | Workspace 1 comes back with one tab. Workspace 2 comes back with its own tab and then "Moved", in that order. `pwd` prints `/tmp`, while the tab's label shows `/private/tmp`. In `layout.json` the tab named "Moved" is listed under the second workspace, not the first. |
| T-51 | Add `tab-numbering = true` to the config, press ⇧⌘,. Select Workspace 2, press ⌘T so that it has two tabs, and go back with ⌥⌘↑. Press ⌘T twice in Workspace 1. Drag tab 2 onto Workspace 2. Then press ⌘T in Workspace 1. Select Workspace 2 and press ⌘3. | Workspace 1's tabs read 1 and 2 with ⌘1 and ⌘2 right after the drop, and the new tab becomes 3 with ⌘3. In Workspace 2 the moved tab is third, shows ⌘3, and ⌘3 selects it. Remove the config line afterwards. |
| T-52 | Press ⌘T. Drag tab 2 onto Workspace 2. Select Workspace 2, press ⌘2 and wait 2 seconds. Run `exit`. | The moved tab closes in Workspace 2, whose first tab is selected again. Workspace 1 is unchanged. The shell count drops by one. |
| T-53 | Press ⌘T. In tab 2 run `sleep 600`. Drag tab 2 onto Workspace 2. Select Workspace 2, press ⌘2, then ⌘W. | The question before closing appears and names `sleep`. Cancel keeps the tab, still sleeping. |
| T-54 | Press ⌘T. In Finder, drag a file over Workspace 2's row in Hangar's sidebar and let go. | The row is not highlighted, and nothing happens to either workspace: only Hangar's own tabs can be dropped there. |
| T-55 | Press ⌘T. Note what `ls ~/Desktop` lists and the shell count. Make sure part of the Desktop shows beside the window. Drag tab 2 out of the window onto the Desktop and let go there. Run `ls ~/Desktop` again. | The Desktop does not take the drop: no file appears on it, such as one named "Hangar Tab", and `ls ~/Desktop` lists the same as before. Both tabs stay in Workspace 1 in the same order, the shell count is unchanged, and no workspace changes. |
| T-56 | Do T-43: drag Workspace 1's only tab onto Workspace 2, so that Workspace 1 closes and the window shows Workspace 2. Press ⌘N to add a workspace, which the window then shows. Look at Workspace 2's row, then select Workspace 2 and the new workspace in turn. | No row shows the drop highlight at any point: Workspace 2's row is plain while another workspace is shown, and shows only the usual selection while it is selected. Remove the config line from T-43 afterwards. |
| T-57 | Set up as T-46 up to the sound: tab 2 of Workspace 1 asks for input, and Workspace 1's row shows the gray "1". Select Workspace 2 and press ⌘T there. Drag its tab 2 slowly, without letting go, onto Workspace 1's row at its right end, then across the row to its icon, then off it, and let go over the terminal. | Over Workspace 1's row the count "1" looks the same at the row's edge and over its content: same colour and weight, with no flip as the pointer crosses from one to the other. After the pointer leaves, the count looks as before the drag, and nothing has moved. |
| T-58 | Give Workspace 1 two tabs and add Workspace 2 (⌘N), then press ⌥⌘↑ so that Workspace 1 is shown. Quit with ⌘Q and launch again (the same layout). Without clicking or pressing anything first, drag tab 2 straight onto Workspace 2's label and hold it there a moment, then let go. | As soon as the pointer is on Workspace 2's row, the row shows the sidebar's drop highlight, also over its label. The drop moves the tab to Workspace 2. |
| T-59 | Press ⌘T, so that Workspace 1 has two tabs. Press ⌘N to add a workspace, then ⌥⌘↑ to show Workspace 1 again, using the keyboard only. Drag tab 2 straight onto the new workspace's label and let go. | The new workspace's row is highlighted over its label as soon as the pointer is on it, and the drop moves the tab there, at once: nothing else has to happen in the window first. |
| T-60 | Press ⌘T, so that Workspace 1 has two tabs. Press ⌥⌘↓ to show Workspace 2, then ⌥⌘↑ to show Workspace 1 again, using the keyboard only. At once, drag tab 2 onto Workspace 2's label and let go. | Workspace 2's row, which was the shown one a moment ago, is highlighted over its label as soon as the pointer is on it, and the drop moves the tab there. |
| T-61 | Add a third workspace (⌘N) and show Workspace 1 again (⌥⌘↑ twice). Press ⌘T. Drag Workspace 3's row above Workspace 2's in the sidebar, and at once drag tab 2 onto Workspace 2's label and let go. Then press ⌘T again, close Workspace 3 (right-click it, "Close Workspace"), and at once drag the new tab 2 onto Workspace 2's label and let go. | Both times Workspace 2's row is highlighted over its label as soon as the pointer is on it, and the drop moves the tab to Workspace 2. |

## Title bar and window size

These follow System Settings > Desktop & Dock > "Double-click a window's title bar to".
The cases assume "Fill" or "Zoom"; with "Minimize" the window goes to the Dock instead,
and with "Do Nothing" nothing happens.

| ID  | Steps                                                                                   | Expected                                                                                   |
|-----|-----------------------------------------------------------------------------------------|--------------------------------------------------------------------------------------------|
| Z-1 | With one tab (no tab strip), double-click an empty part of the title bar. Double-click it again. | The window fills the screen, then returns to its size before.                      |
| Z-2 | Open a second tab so the tab strip shows. Repeat Z-1.                                   | The same.                                                                                  |
| Z-3 | Add `window-show-tab-bar = always`, press ⇧⌘,, and repeat Z-1 with one tab.             | The same.                                                                                  |
| Z-4 | Double-click exactly on the window title text.                                          | The same as on an empty part.                                                              |
| Z-5 | Double-click the title bar above the sidebar, clear of the window buttons.              | The same.                                                                                  |
| Z-6 | Drag the window by the title text, then by an empty part of the title bar. Repeat with a second tab open, so the tab strip shows. | The window moves every time.                                                               |
| Z-7 | Click the red, yellow and green buttons, and double-click a tab.                        | Each does its own thing: double-clicks there do not fill the window.                       |
| Z-8 | Add `window-show-toolbar = true`, press ⇧⌘,. Double-click an empty part of the toolbar, then its sidebar toggle. | The empty part fills the window. The toggle hides the sidebar and does not fill the window. |
| Z-9 | With the sidebar shown, choose Window > Fill. Then drag the window by its title bar down from the top of the screen. Repeat three times. | The sidebar stays shown every time. |
| Z-10 | Fill the window and return it to its size with a title bar double-click, three times. | The sidebar stays shown every time.                                                        |
| Z-11 | After Z-9, press ⌘B twice, then quit and launch.                                       | ⌘B hides and shows the sidebar, and it comes back shown.                                   |

## Mouse in programs that read it

Programs such as `claude`, `vim` or Herdr can ask the terminal for the mouse ("mouse
reporting"). The cases below turn it on by hand and show what the program receives with
`cat -v`. Scrolling and the pointer follow Ghostty.

| ID  | Steps                                                                                   | Expected                                                                                   |
|-----|-----------------------------------------------------------------------------------------|--------------------------------------------------------------------------------------------|
| M-1 | Run `printf '\e[?1000h\e[?1006h'; cat -v`. Turn a mouse wheel one notch down, then up.   | Each notch prints three reports: `^[[<65;…M` down, `^[[<64;…M` up.                          |
| M-2 | In the same `cat -v`, make one fast trackpad flick.                                     | A long run of reports at once, as many as the lines the flick travelled, not six or so.    |
| M-3 | In the same `cat -v`, move the pointer over the terminal. Hold Shift, then let go.       | The pointer is an arrow, an I-beam while Shift is down, and an arrow again after.          |
| M-4 | Press ⌃C, run `printf '\e[?1000l'`, move the pointer over the terminal.                | The pointer is the I-beam again.                                                           |
| M-5 | Run `claude` in Hangar and in Ghostty with the same font size. Scroll its conversation with the wheel and with the trackpad. | Both scroll about as far for the same movement. |
| M-6 | Scroll the scrollback of a plain shell with the wheel.                                  | Three lines a notch, as in Ghostty.                                                        |

## Keyboard

Every command has a menu item and a key. Try each key with the keyboard focus in the
terminal, which is where it usually is.

| ID   | Steps                                                                                   | Expected                                                                                   |
|------|-----------------------------------------------------------------------------------------|--------------------------------------------------------------------------------------------|
| B-1  | Open four tabs. Press ⌘1, ⌘3, ⌘2.                                                       | The first, third and second tab become selected, each with keyboard focus in its terminal. |
| B-2  | With four tabs, press ⌘9. Then press ⌘7.                                                | ⌘9 selects the last tab. ⌘7 does nothing: there is no seventh tab.                         |
| B-3  | Press ⇧⌘] repeatedly, past the last tab. Then ⇧⌘[ past the first.                       | The selection moves one tab at a time and wraps around at both ends.                       |
| B-4  | Open three workspaces. Press ⌥⌘↓ repeatedly, then ⌥⌘↑.                                  | The selection moves down and up the sidebar and wraps around at both ends. The terminal of the selected workspace has keyboard focus. |
| B-5  | Press ⌘N.                                                                               | A new workspace is added and selected, like the "+" in the toolbar.                        |
| B-6  | Press ⌘B twice.                                                                         | The sidebar hides, then shows. The terminal reflows each time and keeps keyboard focus.    |
| B-7  | Hide the sidebar with ⌘B, quit, launch.                                                 | The sidebar is still hidden. ⌘B brings it back.                                            |
| B-8  | Hide the sidebar with the toolbar button, then press ⌘B.                                | The sidebar shows: the key and the button are the same switch.                             |
| B-9  | With the sidebar hidden, press ⌥⌘↓ and ⌘N.                                              | The workspace changes, and a new one is added, without the sidebar in view.                |
| B-10 | Check the File, View and Window menus.                                                  | File has the items of T-15. View has "Toggle Sidebar ⌘B". Window has "Select Next Tab ⇧⌘]", "Select Previous Tab ⇧⌘[", "Select Tab 1" to "Select Tab 8" with ⌘1 to ⌘8, "Select Last Tab ⌘9", "Select Next Workspace ⌥⌘↓" and "Select Previous Workspace ⌥⌘↑". |
| B-17 | With two workspaces and every shell idle, press ⌥⌘W. Then run `sleep 300` in the remaining one and press ⌥⌘W. | The first press closes the selected workspace at once. The second asks "Close This Workspace?" and names `sleep`. |
| B-11 | Run `cat` in a tab and press ⌘1, ⇧⌘], ⌘B.                                               | Each key does its command. Nothing is typed into `cat`.                                    |
| B-18 | With one tab in the workspace, open the Window menu. Then open a second tab and look again. | With one tab, "Select Next Tab", "Select Previous Tab" and "Select Tab 2" to "Select Tab 8" are greyed out. With two, the first three of those are available. |
| B-19 | Close every workspace and open the File, View and Window menus.                          | "Close Workspace", "Clear Screen" and every "Select…" item are greyed out. "New Tab", "New Workspace" and "Toggle Sidebar" are available. |
| B-20 | With two tabs, run `cat` in one and press ⌘5.                                            | Nothing happens and nothing is typed into `cat`: the key of a greyed-out command does nothing. |

### Keys that type into the shell

| ID   | Steps                                                                                   | Expected                                                                                   |
|------|-----------------------------------------------------------------------------------------|--------------------------------------------------------------------------------------------|
| E-1  | Type `echo one two three` without pressing Return. Press ⌘⌫.                            | The line is empty.                                                                         |
| E-2  | Type the same again. Press ⌘←, type `X`. Press ⌘→, type `Y`.                            | The line reads `Xecho one two threeY`.                                                     |
| E-3  | Type the same again. Press ⌥← twice, type `X`. Press ⌥→, type `Y`.                      | `X` is in front of `two`, and `Y` right after `two`.                                       |
| E-4  | Hold ⌘⌫ on an empty line, then on a long line.                                          | Nothing odd is typed or beeps; the long line is emptied.                                   |
| E-5  | Open a rename popover, type a name, press ⌘⌫ and ⌘←.                                    | The text field behaves as any Mac text field: the keys are not sent to the shell.          |
| E-6  | Run `stty -icanon -echo; cat -v` and press ⌘⌫, ⌘←, ⌘→, ⌥←, ⌥→. Afterwards press ⌃C and run `stty sane`, which you will not see as you type it. | It shows `^U`, `^A`, `^E`, `^[b`, `^[f`, each once. Without `-icanon` the terminal's line editing takes `^U` itself and `cat` never gets it, and without `-echo` the terminal shows every key a second time. |
| E-7  | Add `keybind = shift+enter=text:\n` to the config, launch, run `cat -v`, press ⇧↩.      | The cursor moves to a new line: a line feed was sent, where a plain Return sends `^M`.     |
| E-8  | Add `keybind = cmd+backspace=unbind`, launch, type a word, press ⌘⌫.                    | Nothing happens.                                                                           |
| E-9  | Add `keybind = cmd+b=text:hello`, launch, press ⌘B.                                     | `hello` is typed into the shell. "Toggle Sidebar" has no key in the View menu.             |

### Clearing the screen

| ID   | Steps                                                                                   | Expected                                                                                   |
|------|-----------------------------------------------------------------------------------------|--------------------------------------------------------------------------------------------|
| E-10 | Run `seq 1 500` so the screen and the scrollback are full. Press ⌘K.                    | The terminal shows only a prompt, at the top. Scrolling up shows nothing.                  |
| E-11 | Type half a command without pressing Return, then press ⌘K.                             | The screen is cleared and the prompt is back at the top, with the half command still on it. |
| E-12 | Run `seq 1 100; sleep 30` and press ⌘K while the sleep runs.                            | The screen and the scrollback are cleared. Nothing is typed, and the prompt appears when the sleep ends. |
| E-13 | Open `vim` (or `less` on a long file) and press ⌘K.                                     | Nothing changes: a full-screen program keeps its screen.                                   |
| E-14 | With two tabs, fill both with output. Press ⌘K in one, then look at the other.          | Only the tab that had keyboard focus was cleared.                                          |
| E-15 | Check the View menu.                                                                    | It has "Clear Screen ⌘K" above "Toggle Sidebar ⌘B".                                        |

### Keys from the config

Each case adds lines to `~/.config/hangar/config` and needs a relaunch, because the
config is read at launch. Remove the lines afterwards.

| ID   | Steps                                                                                   | Expected                                                                                   |
|------|-----------------------------------------------------------------------------------------|--------------------------------------------------------------------------------------------|
| B-12 | Add `keybind = cmd+j=toggle_sidebar`. Launch.                                           | ⌘J toggles the sidebar, and the View menu shows ⌘J. ⌘B does nothing.                       |
| B-13 | Add `keybind = ctrl+tab=next_tab` and `keybind = ctrl+shift+tab=previous_tab`. Launch.  | ⌃⇥ and ⌃⇧⇥ step through the tabs. ⇧⌘] and ⇧⌘[ do nothing.                                  |
| B-14 | Add `keybind = cmd+b=new_tab`. Launch.                                                  | ⌘B opens a tab. "Toggle Sidebar" has no key in the menu, and ⌘T does nothing.              |
| B-15 | Add `keybind = cmd+b=unbind`. Launch.                                                   | ⌘B does nothing. "Toggle Sidebar" is still in the View menu, without a key.                |
| B-16 | Add `keybind = k=new_tab` and `keybind = cmd+j=fly`. Launch, type `k` in the terminal.  | `k` is typed as usual, and ⌘J does nothing. Both lines are ignored and named in the log (Console, subsystem `com.secfolder.Hangar`, category `Config`). |

## Renaming

A tab shows the name the person gave it, or else the title its terminal reports, or else
the directory its shell is in (its position number with `tab-numbering = true`). A workspace shows the name the person gave it, or else the name that follows its first tab (W-16 to W-21).
Renaming happens in a small popover with one text field.

| ID   | Steps                                                                              | Expected                                                                                     |
|------|------------------------------------------------------------------------------------|----------------------------------------------------------------------------------------------|
| R-1  | Double-click a workspace in the sidebar.                                           | A popover opens next to the row, with a text field holding the current name. The field has keyboard focus. |
| R-2  | Type `Build server`, press Return.                                                 | The popover closes. The row shows "Build server". With `window-title = workspace`, so does the window title while that workspace is selected. |
| R-3  | After R-2, type `echo hi` without clicking anywhere.                               | The text goes into the terminal: the keyboard went back to it.                               |
| R-4  | Right-click a workspace, choose "Rename…".                                         | The same popover opens next to that row.                                                     |
| R-5  | Open a workspace's rename popover, change the text, press Escape.                  | The popover closes and the old name stays. The terminal has keyboard focus.                  |
| R-6  | Open a workspace's rename popover, change the text, click into the terminal.       | The popover closes and the old name stays: only Return keeps a name.                         |
| R-7  | Rename a workspace to nothing (delete all text, press Return).                     | It is called after its first tab again, or "Workspace N" while it has no tabs.               |
| R-8  | Rename a workspace, then add, close and drag other workspaces.                     | The renamed workspace keeps its name.                                                        |
| R-9  | Double-click a tab.                                                                | A popover opens below the tab with an empty text field that has keyboard focus. Its placeholder is what the tab showed. |
| R-10 | Type `Deploy`, press Return.                                                       | The popover closes, the tab shows "Deploy", and the terminal has keyboard focus.             |
| R-11 | Right-click a tab, choose "Rename…".                                               | The same popover opens below that tab.                                                       |
| R-12 | In a tab named "Deploy", run `printf '\e]2;MT title\a'; sleep 5`.                  | The tab keeps showing "Deploy": the person's name outranks the terminal's title.             |
| R-13 | Rename that tab to nothing.                                                        | It shows the terminal's title again, or its shell's directory if the terminal reported none.            |
| R-14 | Open four tabs, name the third one, then close the first and drag the others around. | The named tab keeps its name. With `tab-numbering = true`, unnamed tabs without a terminal title renumber by position.  |
| R-15 | Click an unselected tab once.                                                      | It is selected at once, with no delay waiting for a second click.                            |
| R-16 | Double-click an unselected tab.                                                    | It is selected and its rename popover opens.                                                 |
| R-17 | Open a tab's rename popover, type something, press Escape.                         | The popover closes and the tab's label is unchanged.                                         |
| R-18 | Open a rename popover for one tab, then right-click another tab and choose "Rename…". | Only one popover is open, for the second tab.                                             |

## Finding text

⌘F finds text in the selected tab's terminal, on screen and in the scrollback. For these
cases, fill a tab first. Run `clear`, and then, as a command of its own:
`for i in $(seq 1 120); do echo line $i apple; done; echo Apple pie; echo banana`.

The counts in the cases include that command line, which holds `apple` twice. With `clear`
on the same line, or run after it, the command line is gone: F-2 then reads "121 of 121"
and F-4 "1 of 1".

| ID   | Steps                                                                 | Expected                                                                                      |
|------|-----------------------------------------------------------------------|-----------------------------------------------------------------------------------------------|
| F-1  | Press ⌘F.                                                             | A find bar appears along the top of the terminal, like the system's: a field with a magnifying glass, two arrows and "Done". The field has the keyboard. |
| F-2  | Type `apple`.                                                         | The search runs as you type. The newest match, in "Apple pie", is selected in the terminal, and the field reads "123 of 123". No other match is marked. |
| F-3  | Press Return, then ⇧Return. Then ⌘G and ⇧⌘G.                          | Return and ⌘G go to the next match: from the last one to the first, at the top of the scrollback, which scrolls into view ("1 of 123"). ⇧Return and ⇧⌘G go back. The arrows in the bar do the same. |
| F-4  | Replace the text with `Apple`.                                        | "2 of 2": with a capital letter the search tells upper and lower case apart. `apple` ignored case. |
| F-5  | Replace the text with `zebra`.                                        | "Not found", and nothing is selected in the terminal.                                         |
| F-6  | Press Esc in the field. Open the bar again and click "Done". Open it again and press ⇧⌘F. | Each one hides the bar, takes the selection off the match, and gives the keyboard back to the terminal: what you type next goes to the shell. |
| F-7  | Double-click `banana` in the terminal and press ⌘E.                   | The bar opens with `banana` as its text and "2 of 2". With nothing selected, ⌘E does nothing. |
| F-8  | With the bar open and a text in it, press ⌘T. Then go back to the first tab. | The new tab has no find bar. The first tab still has its bar and its text.              |
| F-9  | With the bar open, click in the terminal and press ⌘F.                | The field has the keyboard again, and the text is still there.                                |
| F-10 | Open the Edit menu.                                                   | It has a "Find" submenu: "Find… ⌘F", "Find Next ⌘G", "Find Previous ⇧⌘G", "Use Selection for Find ⌘E" and "Hide Find Bar ⇧⌘F". Items that would do nothing are greyed out. |
| F-11 | Add `keybind = cmd+alt+f=start_search` to the config and press ⇧⌘,.   | ⌥⌘F opens the bar, the menu shows it, and ⌘F goes to the program in the terminal.             |
| F-12 | With a search open, run a command that prints more matches.           | The counter keeps its number until the next keystroke in the field or the next ⌘G.            |

## Closing while something is running

Closing a tab or a workspace, or quitting the app, asks first when a shell in it is
running a process. With every shell idle, it happens at once. Closing the window quits
the app, so it asks the same question as ⌘Q, once.

The three ask in one way: an alert on the window, a sheet, or an alert of its own while
the window is minimised. Return answers it with its default button, which closes or
quits. One question is open at a time, and a request to close something else is ignored
meanwhile. Logging out, restarting and shutting down the Mac ask nothing.

A shell that ends closes its tab, unless it ended within a second of starting: that tab
stays open with a message, so that a broken shell does not make tabs vanish.

| ID   | Steps                                                                              | Expected                                                                                     |
|------|------------------------------------------------------------------------------------|----------------------------------------------------------------------------------------------|
| K-1  | In a tab at an idle prompt, click the tab's "×".                                   | The tab closes at once, without a question.                                                  |
| K-2  | Run `sleep 300` in a tab. Click the tab's "×". A workspace with a single tab shows no strip and so no "×": open a second tab first, or press ⌘W. | An alert asks "Close This Tab?" and names `sleep` as running in it. The tab stays open.      |
| K-3  | In that alert, click "Cancel".                                                     | The alert goes away. The tab is still there and `sleep` is still running. The terminal has keyboard focus again. |
| K-4  | Click the "×" again, then click "Close".                                           | The tab closes and the shell count goes down by 1.                                           |
| K-5  | With `sleep 300` running, press ⌘W. Repeat with a middle click, and with the context menu's "Close Tab". | Each one shows the same alert.                                         |
| K-6  | Run `claude` (or `top`, `vim`) in a tab, then press ⌘W.                            | The alert names that program.                                                                |
| K-7  | Run `sleep 300 &` so the prompt returns, then press ⌘W.                            | The alert still asks and names `sleep`: a background job also ends with the tab.             |
| K-8  | With the alert open for a tab running `sleep 5`, wait for the sleep to finish, then click "Close". | The tab closes.                                                                  |
| K-9  | Run `sleep 3; exit` in a tab, press ⌘W at once, and leave the alert open.          | When the shell exits, the tab closes on its own and the alert goes away.                     |
| K-10 | Type `exit` in a tab.                                                              | The tab closes without a question.                                                           |
| K-22 | Make new shells end at once, only inside Hangar: add `[[ "$(ps -o comm= -p $PPID)" == *Hangar* ]] && exit 3` as the first line of `~/.zshenv`. Press ⌘T. Remove the line afterwards. | The new tab stays open and reads "The shell ended right after it started, with exit code 3." and that the tab stays open to be read. ⌘W closes it without a question. |
| K-23 | With that line still in place, quit and launch.                                    | Every restored tab is there, each with the same message. None has vanished.                  |
| K-11 | Right-click a workspace whose tabs are all idle, choose "Close Workspace".         | The workspace closes at once.                                                                |
| K-12 | In workspace 1 run `sleep 300` in one tab and `top` in another. In workspace 2 run `vim`. Right-click workspace 1, choose "Close Workspace". | An alert asks "Close This Workspace?" and names `sleep` and `top`, but not `vim`. |
| K-13 | In that alert click "Cancel", then repeat and click "Close".                       | Cancel keeps the workspace and its processes. Close removes it; the shell count drops by its number of tabs. |
| K-14 | With every shell idle, click the window's red close button. Launch again and press ⇧⌘W.| The app quits at once both times: closing the window quits it.                               |
| K-15 | Run `sleep 300` in one tab. Click the window's red close button.                   | An alert asks "Quit Hangar?" and names `sleep`. The window stays open.                       |
| K-16 | Repeat K-15 with ⇧⌘W instead of the red button.                                    | The same alert.                                                                              |
| K-17 | In that alert click "Quit".                                                        | The app quits without a second question, and none of its shells is left running.             |
| K-18 | With every shell idle, press ⌘Q.                                                   | The app quits at once.                                                                       |
| K-19 | Run `sleep 300` in one workspace and `top` in another. Press ⌘Q.                   | An alert asks "Quit Hangar?" and names both `sleep` and `top`. The app keeps running.        |
| K-20 | In that alert click "Cancel", then press ⌘Q again and click "Quit".                | Cancel leaves the window and its processes. Quit ends the app; no `zsh` of it remains.       |
| K-24 | Run `sleep 300` in a tab and press ⌘W. In the alert press Return.                  | The tab closes: Return answers with "Close". The same for a workspace (⌥⌘W) and for quitting (⌘Q, "Quit"). |
| K-25 | Open a second tab and a second workspace, both idle. Run `sleep 300` in the first tab and press ⌘W. With the alert open, press ⌘W, ⌥⌘W, ⇧⌘W and ⌘Q. | The alert stays "Close This Tab?" and names `sleep`. Nothing closes and the app keeps running. |
| K-26 | Run `sleep 300`, minimise the window (⌘M) and press ⌘Q.                            | "Quit Hangar?" shows as an alert of its own, with the app's icon. "Cancel" keeps the app running; "Quit" ends it. |
| K-27 | Run `sleep 300` in a tab. Log out (Apple menu), and log in again.                  | Hangar does not hold the logout up with a question. Its layout is there at the next launch. |
| K-28 | Run `sleep 300` in a tab. Close the window without its red button: press the button through accessibility (`osascript -e 'tell application "System Events" to tell process "Hangar" to click (first button of window 1 whose subrole is "AXCloseButton")'`), or use a window-manager tool's "close window". | "Quit Hangar?" is asked on the window, which stays open. "Cancel" keeps the window and `sleep`. |
| K-29 | With `sleep 300` running, attach the debugger and call `performClose:` on the window (`expr -l objc -- (void)[[[NSApplication sharedApplication] windows][0] performSelectorOnMainThread:@selector(performClose:) withObject:nil waitUntilDone:NO]`). | The same question, and the window stays. With every shell idle, the app quits at once. |
| K-30 | After K-28, add a tab and a workspace, resize the window, minimise and restore it, and enter and leave full screen. | The window follows as before: its title, the sidebar and the terminal size are right. The guard that asks before closing has not cut SwiftUI off from its window. |
| K-31 | Open four tabs and run `sleep 300` in the fourth. Right-click the second and choose "Close Tabs to the Right". | One alert asks "Close These Tabs?" and names `sleep`. "Cancel" closes none and leaves the selection where it was. "Close" closes tabs 3 and 4 and selects the second. |
| K-32 | Run `sleep 300` in one tab and `top` in another, open a third, right-click it and choose "Close Other Tabs". | One alert, naming both `sleep` and `top`.                                         |
| K-21 | With `sleep 300` running, choose Quit from the app's Dock menu.                    | The same "Quit Hangar?" alert.                                                               |

## Claude Code and attention

A tab whose program reports what it is doing has a dot in front of its label:

| Dot                       | The program                                   |
|---------------------------|-----------------------------------------------|
| Gray ring                 | waits for you, with nothing new to tell       |
| Blue, pulsing slowly      | is at work                                    |
| Orange with a halo, still | needs an answer                               |
| Green                     | finished, and you have not seen it yet        |
| Red                       | failed, and you have not seen it yet          |

In the sidebar, a workspace's icon is the Claude logo while Claude Code runs in one of
its tabs, and a terminal otherwise. The logo has the color and the size of the terminal icon. The most urgent dot among its tabs is on the icon's
corner, in this order: orange, red, blue, green, gray ring. The number of its tabs that
need an answer is at the trailing edge of its row.

A tab whose Claude Code stops also asks for attention with a sound. When Claude finished
or failed, the tab shows it until you have the tab in front of you; after that its dot is
the gray ring. When Claude needs an answer, the dot is orange for as long as Claude waits,
also in the tab you are looking at.

Before you start:

- These cases need Claude Code 2.1.295 or newer (`claude --version`). Cases that send a
  prompt use a little of your Claude usage.
- On its first run, and in a folder it has not seen, Claude Code asks for a theme and
  whether it trusts the folder. Answer those first: they are no part of a case.
- Open two tabs first: with one tab a workspace shows no tab strip.
- "A slow task" means this prompt, which keeps Claude busy for about 15 seconds:
  `Run the shell command "sleep 15" and then say done.`
- "A task that asks" means starting Claude with `claude --permission-mode default` and
  giving it this prompt: `Run the shell command "touch /tmp/hangar-asks" and then say done.`
  It asks for permission before it runs the command. Started another way, Claude Code
  runs in its "auto" mode and does not ask, and since 2.1.309 it runs `sleep 15` without
  asking in any mode. Remove `/tmp/hangar-asks` afterwards.
- The sound cases need the Mac's sound on. Each settings case adds a line to
  `~/.config/hangar/config`; press ⇧⌘, to apply it and remove the line afterwards.

### Tabs that run Claude Code

| ID   | Steps                                                                                   | Expected                                                                                   |
|------|-----------------------------------------------------------------------------------------|--------------------------------------------------------------------------------------------|
| A-1  | In a tab, run `claude`.                                                                 | Within a second the tab has a gray ring in front of its label, centered together with it. The workspace's icon in the sidebar turns from a terminal into the Claude logo, with the same ring on its corner. |
| A-2  | Type `/exit` in Claude.                                                                 | The ring goes away and the workspace's icon is a terminal again, as the shell prompt comes back. |
| A-3  | Run `claude` in two tabs of one workspace, then exit one of them.                       | That tab loses its dot. The workspace's row keeps the Claude logo and its dot until the second one exits too. |
| A-4  | Run `claude` in a tab of "Workspace 2", then select "Workspace 1".                      | The row of "Workspace 2" has the Claude logo with a dot. The row of "Workspace 1" has the terminal icon without a dot. |
| A-5  | Run `top`, then `vim`, in a tab.                                                        | No dot on the tab. Its workspace keeps the terminal icon, without a dot.                   |
| A-6  | Run `claude`, rename its tab by hand, then use `/rename` inside Claude.                 | The dot stays in front of the label, whatever the label reads.                             |
| A-7  | Give Claude a slow task and watch its tab and its workspace's row.                      | The dot on the tab and the one on the workspace's icon are blue and pulse slowly while Claude works. Both are a gray ring again when it is done. |
| A-8  | `cd /tmp` and run `claude` there. From another terminal, kill it without letting it say goodbye: `kill -9 "$(claude agents --json \| jq '.[] \| select(.cwd == "/private/tmp") \| .pid')"`, or find its process id with `pgrep -lf claude` and run `kill -9` with that id. | Claude Code's screen stays as it was, because a killed program cleans nothing up, and the shell draws its prompt into it. The dot and the Claude logo are still there: a killed program reports nothing. |
| A-9  | Press Return at that prompt.                                                            | Within a second the dot goes away and the icon is a terminal again.                        |
| A-36 | Run `sleep 600 &` in a tab, then repeat A-8 and A-9 in it. Afterwards end the job with `kill %1`. | They go away at the Return, as in A-9: a job in the background does not keep them. |
| A-39 | Turn on System Settings > Accessibility > Motion > Reduce Motion, then repeat A-7. Turn it off afterwards. | The dots are blue while Claude works and do not pulse. |

### Asking for attention

| ID   | Steps                                                                                   | Expected                                                                                   |
|------|-----------------------------------------------------------------------------------------|--------------------------------------------------------------------------------------------|
| A-10 | In tab 1 give Claude a task that asks, and select tab 2 before it asks.                 | When Claude asks, the dot of tab 1 turns orange, with a halo, and does not pulse. The dot on the workspace's icon does the same, and the row has a gray, bold "1" at its trailing edge. |
| A-11 | Select tab 1, then tab 2, then tab 1 again, without answering Claude.                   | The orange dots and the "1" stay all the while, on the tab and on the workspace's row: Claude is still waiting. No sound plays again. |
| A-12 | Allow the command, and select tab 2 while Claude is still working.                      | The dots turn blue and the "1" goes away as soon as the command is allowed. When Claude is done, the dot of tab 1 and the one on the workspace's icon turn green. |
| A-13 | Select tab 1, then tab 2 again.                                                         | The green dots turn into gray rings and do not turn green again.                           |
| A-14 | Give Claude a slow task and stay on its tab, with Hangar in front, until it is done.    | The dot goes from blue to the gray ring. It never turns green, and no sound plays.         |
| A-32 | Give Claude a task that asks and stay on its tab, with Hangar in front.                 | When Claude asks, the dot of the tab in front turns orange, and so does the one on the workspace's icon. The "needs input" sound plays once. |
| A-15 | Give Claude a slow task in the selected tab of "Workspace 2", then select "Workspace 1". | When Claude is done, the dot on the icon of "Workspace 2" turns green.                    |
| A-16 | Select "Workspace 2".                                                                   | The dot turns into the gray ring.                                                          |
| A-17 | In two tabs of "Workspace 2" let one Claude finish a slow task and another ask, while "Workspace 1" is selected. | The dot on the icon of "Workspace 2" is orange: the more urgent of the two. Its row shows "1". With the workspace selected, the tab that asks keeps its orange dot, also while it is in front. The other tab's green dot turns into the gray ring once it is in front. |
| A-18 | With a green dot on tab 2 in the background, close tab 1, so tab 2 comes on screen.     | The dot turns into the gray ring.                                                          |
| A-40 | In two tabs of "Workspace 2" give Claude a slow task, the second a few seconds after the first, and select "Workspace 1" at once. | When the first is done, the dot on the icon of "Workspace 2" stays blue: work in progress comes before what finished. It turns green when the second is done too. |
| A-41 | Let Claude ask in two tabs of one workspace. Move the pointer over the workspace's row. Then answer one Claude, and then the other. | The row shows "2", also with the pointer over it, then "1", then no number. |

### While Hangar is not in front

| ID   | Steps                                                                                   | Expected                                                                                   |
|------|-----------------------------------------------------------------------------------------|--------------------------------------------------------------------------------------------|
| A-19 | Give Claude a slow task in the tab on screen, then switch to another app with ⌘Tab, keeping the Hangar window in view. | When Claude is done, the sound plays and the dot of the tab on screen turns green, although it is the selected tab. |
| A-20 | Click the Hangar window.                                                                | The green dot turns into the gray ring as Hangar comes to the front.                       |
| A-21 | Open a tab's rename popover and leave it open while Claude finishes a slow task in the tab on screen. | The dot goes from blue to the gray ring, never green, and no sound plays: a popover of the window does not count as leaving it. |

### Sessions after a relaunch

A tab that runs Claude Code is kept with the id of its session, in `layout.json`. After a
relaunch the tab's new shell has `claude --resume <id>` entered in it, once it shows its
first prompt. A session that never got a prompt has no conversation to go back to, so
plain `claude` is entered for it. The id is read from `claude agents --json` about a
second and a half after Claude Code reported a new activity, or that it is idle, so
"wait a few seconds" below means: give it that time before you quit.

A Claude Code that was started with `CLAUDE_CONFIG_DIR` keeps its sessions in that folder.
Hangar reads the variable from the running process, asks for the session with it, saves
it beside the id, and sets it in front of the command it enters.

| ID   | Steps                                                                                   | Expected                                                                                   |
|------|-----------------------------------------------------------------------------------------|--------------------------------------------------------------------------------------------|
| A-42 | In a tab run `claude` and give it a prompt, such as `say hi`. Wait a few seconds after the answer. Quit with ⌘Q and click "Quit". Launch. | The tab comes back with one prompt, and `claude --resume` with an id is entered at it by itself, once. Claude Code opens with the conversation as it was. Within a second the tab has its dot and the workspace its Claude logo. |
| A-43 | After A-42 quit again and read `layout.json`.                                           | The tab has a `claude` entry whose `id` is the one from A-42. Tabs that do not run Claude Code have none. |
| A-44 | Give Claude a prompt in three tabs of two workspaces, one of them a tab that is not selected. Wait a few seconds. Quit, launch, and visit every tab. | Each tab has its own conversation back, also the tabs that were not on screen at launch. |
| A-45 | In a session that has a conversation, type `/clear`, then give a new prompt. Wait a few seconds. Quit, launch. | The session that comes back holds the new prompt only: the one after `/clear`. |
| A-46 | Give Claude a prompt, then type `/exit`. Quit, launch.                                  | The tab comes back as a plain shell, with nothing entered: a session that ended is not brought back. |
| A-47 | Give Claude a prompt, wait a few seconds, then stop the app from Xcode (⌘.) instead of quitting. Launch. | The session comes back: its id is saved when it is found, not only on quit. |
| A-48 | Close a tab that runs Claude Code and confirm. Quit, launch.                            | The tab is gone, and its session is entered nowhere.                                        |
| A-49 | Run `claude` and give it no prompt. Wait a few seconds. Quit, launch.                   | Plain `claude` is entered, and Claude Code opens with nothing in it. No "No conversation found" line. |
| A-50 | Needs a second sign-in. Run `CLAUDE_CONFIG_DIR=$HOME/.claude-test claude`, go through its first-run setup, and give it a prompt. Wait a few seconds. Quit, launch. Afterwards remove `~/.claude-test`. | `CLAUDE_CONFIG_DIR='…/.claude-test' claude --resume` with the id is entered, and the conversation is back. In `layout.json` the tab has a `claude` entry with the session's `id` and its `configFolder`. |
| A-52 | After A-42, with the session resumed, press ⌃C twice to end Claude Code without `/exit`, then press Return at the shell prompt. Quit, launch. | The tab comes back as a plain shell, with nothing entered: Claude Code is gone from it. |
| A-51 | Start Claude with `claude --model` and a model that is not your default, and give it a prompt. Wait a few seconds. Quit, launch. | Claude Code comes back on that model, which it keeps itself. The flag is not entered again: only `claude --resume` and the id are. |

### Sound

| ID   | Steps                                                                                   | Expected                                                                                   |
|------|-----------------------------------------------------------------------------------------|--------------------------------------------------------------------------------------------|
| A-22 | With no `attention-sound` lines in the config, repeat A-10.                             | The app's own "needs input" sound plays once as the dot turns orange. |
| A-23 | Repeat A-12.                                                                            | The app's own "finished" sound plays once as the dot turns green. It is not the same as the one in A-22. |
| A-24 | Let two background tabs finish slow tasks a few seconds apart.                          | The "finished" sound plays twice, once for each tab.                                       |
| A-25 | Add `attention-sound = none`, press ⇧⌘,. Repeat A-10 and A-12.                          | The dots change as before. No sound plays.                                                 |
| A-26 | Change the line to `attention-sound = Funk`, press ⇧⌘,. Repeat A-10 and A-12.           | "Funk" plays for both.                                                                     |
| A-27 | Set `attention-sound = none` and add `attention-sound-needs-input = Hero`, press ⇧⌘,. Repeat A-10 and A-12. | "Hero" plays when Claude asks. Nothing plays when it is done.          |
| A-28 | Replace both lines with `attention-sound-finished = none`, press ⇧⌘,. Repeat A-10 and A-12. | The app's "needs input" sound plays when Claude asks. Nothing plays when it is done.                          |
| A-29 | Set `attention-sound = /System/Library/Sounds/Submarine.aiff`, press ⇧⌘,. Repeat A-12.  | That file plays. A path that starts with `~` works too.                                    |
| A-30 | Set `attention-sound = Nope`, press ⇧⌘,. Repeat A-12.                                   | The dot turns green and nothing plays. The log names the sound (Console, subsystem `com.secfolder.Hangar`, category `Sound`). |
| A-31 | Set `attention-sound = Funk` and add `attention-sound-finished = default`, press ⇧⌘,. Repeat A-10 and A-12. | "Funk" plays when Claude asks. The app's own "finished" sound plays when it is done. |
| A-33 | Add `attention-sound-in-focused-tab = false`, press ⇧⌘,. Repeat A-32, then A-10.        | In the tab in front the dot turns orange without a sound. The tab in the background still plays its sound. |
| A-34 | With that line still in place, give Claude a task that asks in the tab on screen and switch to another app before it asks. | The sound plays: with Hangar behind another app, no tab counts as the one in front. |
| A-35 | Change the line to `attention-sound-in-focused-tab = flase` (a typo), press ⇧⌘,. Repeat A-32. | The sound plays, as with no line. The log names the line (Console, subsystem `com.secfolder.Hangar`, category `Config`). |
| A-37 | Remove the line. In tab 1 run `sleep 3; for i in {1..20}; do printf '\e]7501;state=blocked:app=test\a'; sleep 0.1; printf '\e]7501;state=working:app=test\a'; sleep 0.1; done; printf '\e]7501;state=clear\a'` and select tab 2 at once. | For four seconds tab 1 flips between asking and not asking. Its sound plays two or three times, not twenty: a tab is heard once in two seconds. |
| A-38 | In tab 1 run `sleep 3; printf '\e]7501;state=error:app=claude-code\a'` and select tab 2 at once. Afterwards press Return in tab 1. | Tab 1 gets a red dot, the workspace's icon turns into the Claude logo with a red dot on its corner, and the system sound "Basso" plays. Selecting tab 1 turns both dots into gray rings, and the Return takes them off and brings the terminal icon back. |

## Settings

Each case adds a line to `~/.config/hangar/config`. Press ⇧⌘, to apply it, or launch
again. Remove the line afterwards.

| ID   | Steps                                                                                   | Expected                                                                                   |
|------|-----------------------------------------------------------------------------------------|--------------------------------------------------------------------------------------------|
| G-1 | With no such lines in the config, check each behaviour below. | Tabs show the directory of their shell, the layout and the directories come back, and new tabs inherit the directory. |
| G-2 | With no `tab-numbering` line, look at the tabs of a workspace with several. | Every tab without a name shows the directory of its shell, with `~` for the home directory. Named tabs keep their names. |
| G-3 | `cd /tmp` and press Return. | Within a second the tab reads `/private/tmp`. A tab whose program set a title keeps showing that title: the directory shows only while there is none. |
| G-4 | `cd` into a deeply nested folder in a narrow window. | The label is cut at its start, so the last folders stay readable. |
| G-5 | Rename a tab, then clear its name. | The name shows while it is set; the directory shows again after it is cleared. |
| G-6 | Add `tab-numbering = true`, press ⇧⌘,. Then remove the line and press ⇧⌘, again. | At once, the tabs without a name show their position numbers. Without the line they show directories again. |
| G-7  | Add `tab-inherit-working-directory = false`, press ⇧⌘,. `cd /tmp`, press ⌘T.            | The new tab starts in the home directory.                                                  |
| G-8  | Add `tab-restore-working-directory = false`, press ⇧⌘,. `cd /tmp` in a tab, quit, launch. | The tab comes back in the home directory, and `layout.json` has no `directory` entries.  |
| G-34 | Add `tab-restore-claude-code-session = false`, press ⇧⌘,. Run `claude` in a tab, give it a prompt, wait a few seconds, quit, launch. Then remove the line. | The tab comes back as a plain shell, with nothing entered, and `layout.json` has no `claude` entries. The tab still has its dot and the workspace its Claude logo while Claude Code runs. |
| G-9  | Arrange several workspaces and tabs. Add `window-save-state = never`, quit, launch.     | One window with "Workspace 1" and one tab. `layout.json` still holds the arrangement from before. |
| G-10 | With that setting, add tabs and workspaces, quit, launch.                               | "Workspace 1" with one tab again: nothing was saved.                                       |
| G-11 | Remove the line, quit, launch.                                                          | The arrangement from before G-9 is back.                                                   |
| G-12 | Change `font-size` in the config and press ⇧⌘,.                                         | Every terminal takes the new size at once.                                                 |
| G-13 | Add `keybind = cmd+j=toggle_sidebar`, press ⇧⌘,.                                        | ⌘J toggles the sidebar and the View menu shows ⌘J, without a relaunch.                     |
| G-14 | Check the Hangar menu.                                                                  | It has "Reload Configuration ⇧⌘,".                                                         |
| G-15 | Add `tab-numbering = ture` (a typo), press ⇧⌘,. | Tabs keep showing directories. The log names the line (Console, subsystem `com.secfolder.Hangar`, category `Config`). |
| G-16 | Add `tab-numbering = True`, press ⇧⌘,. | Numbering turns on: `true` and `false` are read in any letter case. |
| G-17 | With no `window-show-tab-bar` line, look at a workspace with one tab.                   | It has no tab strip and no "+" for a tab. The terminal starts right below the title bar.   |
| G-18 | Press ⌘T, then close the second tab.                                                    | The tab strip shows with two tabs and goes away again with one.                             |
| G-19 | Add `window-show-tab-bar = always`, press ⇧⌘,.                                          | Every workspace shows its tab strip, also with one tab or none.                             |
| G-20 | Change the line to `window-show-tab-bar = never`, press ⇧⌘,.                            | No workspace shows a tab strip, however many tabs it has. ⌘T and the tab keys still work.   |
| G-21 | With no `macos-titlebar-style` line, look at the title bar and the tab strip.           | Both have the terminal's background colour, so the window is one surface from its top edge down. |
| G-22 | Add `macos-titlebar-style = native`, press ⇧⌘,.                                         | The title bar and the tab strip take the system's own background. The terminal keeps its colour. |
| G-23 | Change the line to `macos-titlebar-style = hidden`, press ⇧⌘,.                          | The title bar is see-through again, and the log names the line: `hidden` and `tabs` are not supported. |
| G-24 | With no `window-show-toolbar` line, look at the top of the window and the sidebar.     | The title bar is slim and has no buttons besides the window's own. The "+" that adds a workspace is at the bottom of the sidebar. |
| G-25 | Add `window-show-toolbar = true`, press ⇧⌘,.                                            | The title bar grows into a toolbar with the sidebar toggle and a "+" that adds a workspace. The "+" at the bottom of the sidebar is gone. |
| G-26 | Remove the line, press ⇧⌘,.                                                             | The toolbar and its buttons go away, the title bar is slim again, and the "+" is back at the bottom of the sidebar. |
| G-27 | With no `window-title` line, select tabs, rename one, run `vim` in another. | The window title always reads what the selected tab shows in the tab strip: its name, or else its terminal's title, or else the directory of its shell. |
| G-28 | Add `window-title = workspace`, press ⇧⌘,. Select tabs and workspaces, and rename a tab. | The window title is always the name of the selected workspace, whatever the tab is called. |
| G-29 | With no `window-title` line, add `tab-numbering = true`, press ⇧⌘,. | An unnamed tab without a terminal title gives the window its position number as the title. |
| G-30 | With no `window-title` line, close every tab of a workspace. | The window title is the workspace's name while it has no tab. |
| G-31 | Add `mouse-scroll-multiplier = discrete:1`, press ⇧⌘,, repeat M-1.                      | One report a notch.                                                                        |
| G-32 | Change it to `mouse-scroll-multiplier = 2`, press ⇧⌘,, repeat M-1 and M-6.               | Two reports a notch, and two lines a notch in the scrollback. A trackpad scrolls twice as far as before. |
| G-33 | Change it to `mouse-scroll-multiplier = fast`, press ⇧⌘,.                               | Scrolling is as with no line (three a notch), and the log names the line.                  |

## Config and appearance

| ID  | Steps                                                                                         | Expected                                                                                     |
|-----|-----------------------------------------------------------------------------------------------|----------------------------------------------------------------------------------------------|
| C-1 | Open several tabs. Switch the system between light and dark appearance.                       | Every terminal takes the theme of the new appearance, including tabs that were not on screen. The padding color follows. |
| C-2 | Change `font-size` in the config, then switch the system appearance.                          | Terminals use the new size. The config is read again only on an appearance change or at launch.       |
| C-3 | Quit the app. Rename `~/.config/hangar` to `~/.config/hangar.off`, launch.                    | The app runs with default font and colors, and 2 points of space around the terminal's text. Rename the folder back afterwards. |
| C-4 | Set `font-family` to a name that is not installed, switch the system appearance.              | Terminals fall back to the system monospaced font.                                           |
| C-5 | With `macos-option-as-alt = left`: type some words, press left Option+B. Then press right Option+B. | Left Option+B moves the cursor back a word. Right Option+B types the character your keyboard layout gives. |
| C-6 | Add `metal-renderer = true`, press ⇧⌘,. Run `ls -la` and `top`, select text, switch tabs and workspaces, resize the window, drag a tab to another workspace. Then remove the line and press ⇧⌘, again. | Every terminal, including tabs that were not on screen, draws with Metal: same font, colors, cursor and selection as before. Nothing goes blank after a switch or a move. Without the line, terminals draw with Core Graphics again. |

## Importing Claude Code sessions

Hangar can bring over the Claude Code sessions that run in other terminals. For these
cases, start `claude` in a folder in another terminal and give it a prompt, so that the
session has a conversation.

| ID   | Steps                                                                 | Expected                                                                                      |
|------|-----------------------------------------------------------------------|-----------------------------------------------------------------------------------------------|
| I-1  | With that session running, do a fresh launch.                         | A sheet "Import Claude Code Sessions" lists every Claude Code session that runs in a terminal: its name, its folder with `~`, "Idle" or "Busy", and how long ago it started. Nothing is ticked and "Import" is greyed out. A warning says the sessions keep running where they are. |
| I-2  | Tick the session and click "Import".                                  | A workspace is added after the existing ones and selected. Its one tab starts in the session's folder and enters `claude --resume` with the session's id; the conversation is back. The original keeps running in the other terminal. |
| I-3  | Choose File ▸ Import Claude Code Sessions….                           | The sheet opens again. The session that now runs in Hangar is not in the list, neither as Hangar's process nor as the original elsewhere. |
| I-4  | Click "Cancel", or press Esc.                                         | The sheet closes and nothing changes.                                                         |
| I-5  | Quit every Claude Code session outside Hangar and choose the menu command. | The sheet says "No Claude Code sessions are running." in place of a list.                |
| I-6  | Quit, launch.                                                         | No sheet: it is offered on the first launch only, the one with no saved layout.               |
| I-7  | Tick two sessions and import.                                         | One workspace each, in the order of the list. The first is selected.                          |
| I-8  | Do a fresh launch with a Ghostty config to copy and a session running elsewhere (see Y-1). | "Use your Ghostty settings?" comes first. The import sheet opens once that is answered. |

## Ghostty settings and themes

On the first launch that finds Ghostty settings and no Hangar config, Hangar offers to
copy them, once. Hangar also comes with Ghostty's collection of themes.

For these cases Ghostty need not be installed. Its config is a text file: put a few lines
into `~/.config/ghostty/config`, for example `font-size = 18` and
`theme = light:My Light,dark:Xcode Dark hc`, and a file `~/.config/ghostty/themes/My Light`
with `background = #fdf6e3`. The question is remembered as asked in the app's defaults:
`defaults delete com.secfolder.Hangar.debug ghosttyImportWasOffered` (without `.debug` for
a release build) makes Hangar ask again.

| ID   | Steps                                                                 | Expected                                                                                      |
|------|-----------------------------------------------------------------------|-----------------------------------------------------------------------------------------------|
| Y-1  | With that Ghostty config, no Hangar config and the question not yet asked, launch. | The window asks "Use your Ghostty settings?", with "Copy Settings" and "Not Now".  |
| Y-2  | Click "Copy Settings".                                                | The terminal takes the settings at once: the font size and the theme. Hangar's `config` holds Ghostty's lines under a comment naming the file they came from, also the ones Hangar does not understand. `themes/My Light` is there. Ghostty's own files are unchanged. |
| Y-3  | Switch the system between light and dark.                             | Dark shows "Xcode Dark hc", although Hangar's `themes` folder has no such file: the theme comes with the app. |
| Y-4  | Quit, launch.                                                         | No question. Change Ghostty's config: nothing changes in Hangar.                              |
| Y-5  | Remove Hangar's config, make Hangar ask again (see above), launch and click "Not Now". Quit, launch. | Nothing is written. The second launch does not ask, although Hangar still has no config. |
| Y-6  | With a Hangar config in place and the question not yet asked, launch.  | No question.                                                                                  |
| Y-7  | With no Ghostty config but the template Ghostty writes on its first launch (all comments), launch. | No question: there is no setting to copy.                              |
| Y-8  | Put `theme = Dracula` into Hangar's config with no `themes` folder, press ⇧⌘,. Then add a file `themes/Dracula` with another background and press ⇧⌘, again. | First the theme that comes with the app, then your own file of the same name. |
| Y-9  | Give Ghostty a config in both places, `~/.config/ghostty/config` and `~/Library/Application Support/com.mitchellh.ghostty/config`, one of them with a `config-file` line. Copy. | Hangar's config has the lines of both, in that order, and those of the included file after the file that names it. No `config-file` line is left. |

## Relay (experimental)

With `experimental-relay = true` in the config, a new tab's shell runs behind the relay
(#77), in a session of its own (#59, #57, #79): the app has Hangar's daemon start a
session for the tab, a process of Hangar's own program (`Hangar session serve`), which
holds the shell's pty, is the daemon's child, and outlives the app. A
headless terminal in that process reads the output first and answers the questions
programs ask the terminal, and the window's terminal gets what is left to show. A tab
on the relay has to work as any other tab does, so most cases here repeat a case from
another section in such a tab.

The window and that session talk through the session protocol (#58): everything the
window tells the session, and everything that comes back, travels as frames over the
session's Unix socket, in `$TMPDIR/hangar-debug/` for a debug build. Nothing on screen
shows it. So every case
in this section is also a case for the protocol and for the process: typing and
pasting, each answer coming once, the size, the title and the dots, what the tab runs
and where, the end of a shell, and a shell that prints faster than the window shows.
The cases that are only about the protocol are X-75 to X-80, those about the
process X-81 to X-99, and those about what outlives the app X-100 to X-124.

A tab on the relay runs nowhere else. When its session cannot be started, or goes
away while Hangar runs, the tab says so in its terminal and stays open (X-86 to X-89):
it does not fall back to a session inside the app, and not to the old view. A session
that is gone when Hangar launches is replaced by a new one, without a word (X-106). Tabs without the
setting are as they always were, and start no process (X-42).

Before you start:

- Add the line to the config and launch, unless a case says otherwise. The setting is
  read for each new tab: a tab keeps the way it was opened with.
- Start every run of this section from a fresh launch as the conventions say it for
  this setting, and end it the same way: quit, then end the sessions that are left.
  A session that an earlier run left behind is found again by the next launch.
- Nothing in a tab tells one on the relay from another. The log does: each such tab
  writes "runs in a session of its own" when it opens (Console, subsystem
  `com.secfolder.Hangar`, category `Terminal`), then "The session ‹id› of … was
  started, process N", and "The session speaks protocol 1, with SwiftTerm+…" once its
  session has said hello (X-75). A tab that comes back at a launch writes "The session
  ‹id› of … was found, process N", or "… is gone" and then the lines of a new one. When
  such a tab closes, the log says "The connection to a tab's session ended". The app
  does not say how the session's process ended: it is not its child. The session says
  it itself, in category `Session`: "The window is gone, and no shell runs: the session
  ends", "The shell ended, and no window is connected: the session ends", or "Signal
  15 arrived: the session ends, and its shell with it". So does the Window menu: "Reattach Tab" is greyed out unless the selected
  tab is on the relay (X-48).
- The session process writes to the same log, as a process named `Hangar` with a pid
  of its own (`hangar-session` for a session from before #79), in category `Session`: who its window is, how the connection ended, a signal that
  arrived, "No window is connected: the shell runs on" when Hangar quits. What went
  wrong there is written as an error, as in the app (type `E` in
  the compact style, where a notice is `Df`). To read both together from a terminal:
  ```bash
  /usr/bin/log show --last 5m --style compact --predicate 'subsystem == "com.secfolder.Hangar" AND (category == "Terminal" OR category == "Session")'
  ```
- A line in the log that says "The session sent what cannot be read", "The window sent
  what cannot be read", "The session ended the connection", "The connection to a tab's
  session was lost", "is given up" or "could not be started" is a failure of whatever
  case was running, unless the case is about that. So is any line of type error in
  category `Session`. "Nothing reads the connection any more" from a session whose tab
  was just closed is a notice, and no failure: its window stopped reading while it was
  still writing. The daemon writes in category `Daemon`, and so does the app about it:
  "A session was started by the daemon on …" is the ordinary line, and "by the app
  itself" says that the daemon was not used (Background sessions).
- "Ask" means: run `printf '<question>'; sleep 1; cat -v`, press Return after a second,
  then ⌃C. The line `cat -v` prints then is what a program got back from the terminal,
  with `^[` for Escape. The same text one line above is the terminal's echo of it. An
  answer that came twice shows twice in each line. End `cat` with ⌃C and not with ⌃D: a
  ⌃D too many, at the prompt, ends the shell and closes the tab.
- Cases that say "as without the relay" are compared with a tab opened without the
  setting: open one first, add the line, press ⇧⌘, and open a second tab (X-29).

| ID   | Steps                                                                                   | Expected                                                                                   |
|------|-----------------------------------------------------------------------------------------|--------------------------------------------------------------------------------------------|
| X-1  | Do a fresh launch with the setting on. Check the log and the shell count.               | The window of L-1, with a shell prompt. The log has one "runs in a session of its own" line. The shell count is 1. |
| X-2  | Type `echo hi` without clicking anywhere first, and press Return. Then repeat E-1 to E-3. | The text goes into the terminal and `hi` is printed. ⌘⌫, ⌘←, ⌘→, ⌥← and ⌥→ edit the line as in E-1 to E-3. |
| X-3  | Run `ls -G /`, then `printf '\e[31mred\e[0m \e[1mbold\e[0m \e[38;2;0;200;0mgreen\e[0m 日本 👍\n'`. | Folders are coloured, and the line shows red, bold and green text, two wide characters and the emoji, as without the relay. |
| X-4  | Copy two lines of text in another app. Paste them at the prompt with ⌘V. Then run `cat`, paste again, and press ⌃D. | At the prompt both lines are on the command line and nothing runs until Return: the shell was told a paste began and ended. In `cat` the two lines come out as they were copied. |
| X-5  | Run `stty size`, resize the window, run it again. Then run `top` and resize the window. | The rows and columns follow the window each time. `top` redraws to the new size at once, with no stray lines. |
| X-6  | Resize the window while tab 2 is selected, then switch to tab 1, a tab on the relay, and run `stty size`. | Tab 1 reports the new size, not the one it had when it was last on screen (S-14). |
| X-7  | Ask `\e[c\e]11;?\a\e[6n`.                                                               | Three answers, each once: `^[[?65;…c`, `^[]11;rgb:…^[\` with the terminal's background colour, and `^[[1;1R` or another cursor position. |
| X-8  | Ask `\e_Gi=31,s=1,v=1,a=q,t=d,f=24;AAAA\e\\\e[?2048h\e[?2048l`.                         | Two answers, each once: `^[_Gi=31;OK^[\` and `^[[48;` followed by the rows, the columns and the size in pixels. The window's terminal gives these two. |
| X-9  | Ask `\e[16t\e[18t\e[14t`, then run `stty size`.                                         | `^[[6;H;Wt`, `^[[8;R;Ct` and `^[[4;P;Qt`, each once. R and C are what `stty size` prints, P is R times H, and Q is C times W. |
| X-10 | Ask `\e[?u\e[?2026$p\e[>q\eP+q544e\e\\`.                                                | Four answers, each once: `^[[?0u`, `^[[?2026;2$y`, `^[P>\|SwiftTerm…^[\` and `^[P1+r544E=…^[\`. |
| X-11 | Run `seq 1 500 \| less`. Scroll with the keys and with the wheel, then press `q`.        | `less` takes the whole terminal and scrolls. After `q` the screen from before is back, with the prompt under the command. |
| X-12 | Run `vim`, type a few lines, move with the arrow keys, then `:q!`. Press ⌘K while it is open. | `vim` draws and takes the keys. ⌘K changes nothing while it is open (E-13). After `:q!` the screen from before is back. |
| X-13 | Repeat M-1, M-3 and M-4. In the same `cat -v`, also click in the terminal.              | The wheel reports of M-1, a report `^[[<0;…M` and `^[[<0;…m` for the click, and the pointer of M-3 and M-4. |
| X-14 | Run `printf '\e]2;MT title\a'; sleep 5`.                                                | The tab shows "MT title" during the sleep, and so does the window's title (S-11, G-27). |
| X-15 | With two tabs, run `sleep 3; printf '\e]7501;state=working:app=test\a'; sleep 5; printf '\e]7501;state=clear\a'` in one. | Three seconds in, the tab gets a blue dot that pulses, and the workspace's icon the same dot. Five seconds later both are gone. |
| X-16 | Repeat T-46 up to the sound, without the drag: `sleep 3; printf '\e]7501;state=blocked:app=test\a'; sleep 120`, and select the other tab at once. Then press ⌃C in the tab and Return at its prompt. | An orange dot on the tab, on the workspace's icon, a "1" on the row, and the sound. The Return at the prompt takes them away within a second (A-9). |
| X-17 | Run `claude` in a tab. Give it a slow task. Then type `/exit`.                          | A-1, A-7 and A-2: a gray ring within a second and the Claude logo on the workspace, blue and pulsing while it works, and both gone at `/exit`. The headless terminal told Claude Code that the terminal takes its status. |
| X-18 | In `claude`, type a line and press ⇧↩, type a second line, paste a few lines, scroll the conversation with the wheel, and send a prompt. | As without the relay: ⇧↩ makes a new line and does not send, the paste arrives whole, the wheel scrolls the conversation, and the colours are the same. |
| X-19 | Repeat A-10 and A-12: a task that asks (`claude --permission-mode default`, with the `touch` prompt) in tab 1, with tab 2 selected. | The orange dot, the "1" and the sound when Claude asks; blue once the command is allowed; green when it is done. |
| X-20 | Repeat A-42: give Claude a prompt, wait a few seconds, quit, launch.                    | The tab comes back with one prompt, and `claude --resume` with the id is entered at it by itself, once, and not on top of anything the shell printed. |
| X-21 | Repeat F-1 to F-7 in a tab on the relay.                                                | The same counts, the same match selected and scrolled into view, and the same keys.        |
| X-22 | `cd /tmp` and press Return. Press ⌘T. Then `cd` into another folder in one tab, quit, launch. | The tab's label reads `/private/tmp` within a second (G-3). The new tab starts there (N-1). After the launch each tab is in the folder it was left in (D-1). |
| X-23 | Open three tabs in two workspaces. Quit, launch, and visit every tab.                   | Every tab is back as it was left, with its prompt and what was above it, at the full width (X-100). The log has a "was found" line for each and no "runs in a session of its own", and the shell count is 3, with the pids of before the quit. |
| X-24 | Run `sleep 300` in a tab and press ⌘W. Click "Cancel", press ⌘W again and click "Close". Check the shell count and `pgrep -l sleep`. | The alert names `sleep` (K-2). After "Close" the shell count is down by 1 and that `sleep` is gone. |
| X-25 | Run `sleep 300` in one workspace and `top` in another, both in tabs on the relay. Press ⌘Q. Then launch. | No alert comes: both run in sessions, which quitting leaves running, and "Quit Hangar?" asks only about tabs on the old view (X-113 has one of each). After the quit the app is gone, and both sessions, the `sleep` and the `top` are there (X-100). The launch brings both tabs back as they were. Without the setting this is K-19 and S-10, unchanged: the alert names both, and nothing is left after "Quit". |
| X-26 | With two tabs, type `exit` in one. Then repeat K-22.                                    | The tab closes and its neighbour has the keyboard (S-5). In K-22 the new tab stays open and reads that the shell ended right after it started, with exit code 3. |
| X-27 | Repeat E-10, E-11 and E-12.                                                             | ⌘K clears the screen and the scrollback, the prompt comes back at the top with a half-typed command still on it, and nothing is typed into a running program. |
| X-28 | In tab 1 run `sleep 5; echo done`. Switch to tab 2 at once, wait 10 seconds, switch back. | "done" is printed (S-3).                                                                  |
| X-29 | Launch without the setting. In the tab, run `sleep 600`. Add the line, press ⇧⌘, and press ⌘T. Remove the line, press ⇧⌘, and press ⌘T again. | Tab 1 keeps running its `sleep`. Only tab 2 writes "runs behind the relay" to the log. All three tabs take typing and print as usual. |
| X-30 | Run `seq -f %.0f 1 1000000` (plain `seq` prints `1e+06` for the last line). Then run `yes` and press ⌃C after a few seconds. Watch Hangar's memory in Activity Monitor meanwhile. | `seq` ends with `1000000` at the bottom. `yes` stops within a second of ⌃C. The window stays responsive, and the memory does not keep growing while `yes` runs. A tab on the relay takes longer for the same output than one without: about two and a half times, in a debug build. |
| X-31 | Run `head -c 300000 /dev/urandom`, then type `reset` and press Return, even if the prompt looks broken. Then ask `\e[c`. | After `reset` the prompt is clean and takes typing. The question gets one answer. |
| X-32 | Ask `\e]11;?\a\e]10;?\a`. Switch the system between light and dark appearance, with a theme for each or with no theme, and ask again. | The terminal takes the colours of the new appearance (C-1), and the answers change with it: each time they are the background and the foreground that are on screen. |
| X-33 | Add `background = #102030` and `palette = 1=#cc0000` to the config, press ⇧⌘,. Ask `\e]11;?\a\e]4;1;?\a`. | The terminal turns dark blue. The answers are `rgb:1010/2020/3030` and `rgb:cccc/0000/0000`. Remove the lines afterwards. |
| X-34 | Ask `\e[16t`. Change `font-size` in the config, press ⇧⌘,. Ask again, and run `stty size`. | The terminal takes the new size (G-12). The second answer has the new height and width of a cell, and `stty size` the new rows and columns. |
| X-35 | Ask `\e]12;?\a`. Then run `printf '\e]12;#ff8800\a'` and ask again.                     | First the foreground colour, then `rgb:ffff/8888/0000`, as without the relay.              |
| X-36 | Run `printf '\e[?1004h'; cat -v`. Switch to another app and back. Press ⌃C and run `printf '\e[?1004l'`. | `^[[O` when Hangar loses the focus and `^[[I` when it has it again, each once. One of the two may also show right at the start. |
| X-37 | Run `printf '\e]52;c;%s\a' "$(printf hello \| base64)"`, then `pbpaste`. Then ask `\e]52;c;?\a`. | `pbpaste` prints `hello`. The question is answered as without the relay.                |
| X-38 | Repeat E-7 and C-5 in a tab on the relay.                                               | The key from the config types its text, and each Option key does what `macos-option-as-alt` says. |
| X-39 | On macOS 27, repeat T-47 with a tab on the relay.                                       | The moved tab keeps running, and its dot moves with it to the other workspace.             |
| X-40 | Run `tmux`, split its window, run `ls -G` in a pane, and detach.                        | `tmux` starts without a delay, draws its panes and status line, and takes the keys, as without the relay. |
| X-41 | Change the line to `experimental-relay = yes`, press ⇧⌘, and press ⌘T.                  | The new tab writes no relay line: the setting is off. The log names the line (category `Config`), as in G-15. |
| X-42 | Remove the line and do a fresh launch. Repeat L-1 to L-3, S-11, S-13, K-2 and A-1, and ask `\e[c`. | No session line in the log, no `session serve` process, no daemon registered by this launch, and no `$TMPDIR/hangar-debug/` made by it (X-114). Everything is as it was before the setting existed, and the question gets one answer. |
| X-43 | Add `background = #102030` to the config, press ⇧⌘,. In a tab on the relay run `printf '\e]11;#ff0000\a'` and ask `\e]11;?\a`. Switch the system between light and dark appearance, and ask again. Remove the line afterwards. | The terminal turns red, and the first answer is `rgb:ffff/0000/0000`. With the new appearance the terminal is dark blue again, and the answer is `rgb:1010/2020/3030`: what is on screen, not what the program had set. |
| X-44 | Ask `\e[5\x18n`, then `\e]11;?\x18` followed by `\e[5n`.                              | The first gets one `^[[0n`: a cancel character does not end a control sequence. The second gets one `^[[0n` and no colour: it does cancel a command. |
| X-45 | Run `sh -c 'seq -f %.0f 1 3000000; echo LAST'`. Then press ⌘T and run `exec sh -c 'seq -f %.0f 1 3000000; echo LAST'` in the new tab. Check the shell count afterwards. | In the first tab `3000000` and `LAST` are the last lines above the prompt. The second tab closes by itself when the output is through, the app keeps running, and the shell count is down by one. |
| X-46 | Run `printf '\xc3\e[5n\xa9\n'`, in a tab on the relay and in one without.              | Both tabs show the same, and neither shows an `é`: the question that was answered in between does not join the two halves of the character. The `0n` on the next prompt is the answer. |
| X-47 | Add `metal-renderer = true` beside the relay line and launch. In a tab on the relay run `ls -la` and `top`, select text, resize the window, press ⌘T and switch between the tabs, and ask `\e[c`. Then remove the `metal-renderer` line and press ⇧⌘,. | As in C-6: the terminal draws with Metal, with the same font, colours, cursor and selection, also in the new tab, and nothing goes blank. The question gets one answer. Without the line the terminals draw with Core Graphics again, and still take typing. |

### Reattach and Detach

A tab on the relay can lose its terminal view and get a fresh one (#78), because the
headless terminal, in the tab's session process, holds everything the view shows. "Reattach Tab" in the Window menu
replaces the selected tab's view with a new one, painted from the headless terminal.
"Detach Tab" leaves the tab without a view until it is reattached, while its shell runs
on. This is what attaching to a session after a quit will do, tried inside one launch.

Before you start:

- Both commands are in the Window menu, after "Select Last Tab", and have no keys. To
  give them keys for these cases, add `keybind = cmd+shift+r=reattach_tab` and
  `keybind = cmd+shift+d=detach_tab` to the config.
- "Reattach" and "Detach" mean: choose the command, with the tab selected.
- Every Reattach writes one line to the log (category `Terminal`): "The repaint matches
  the headless terminal", with the size of the paint and the time the view took to read
  it, or "The repaint differs from the headless terminal in", with what differs: the
  scrollback and the screen, the screen of the full-screen program, the cursor, the
  modes, the colors. A line that says "differs" is a failure of the case, whatever the
  screen looks like. So is "The repaint was not compared with the headless terminal":
  the app and the session are then not built from the same SwiftTerm.
- "As before" means: as on a screenshot taken right before the Reattach.

| ID   | Steps                                                                                   | Expected                                                                                   |
|------|-----------------------------------------------------------------------------------------|--------------------------------------------------------------------------------------------|
| X-48 | Launch without the setting and open the Window menu. Add the line, press ⇧⌘, and open the menu again. Press ⌘T and open it in the new tab, then select the first tab and open it. Remove the line, press ⇧⌘, and open it. Close the second tab and open it. | Without the setting the menu has neither command. With it, both are there after "Select Last Tab": greyed out in the first tab, which was opened before the setting, and both available in the second. They stay after the line is removed, for as long as the second tab is open, and are gone once it is closed. |
| X-49 | Run `ls -G /`, then `printf '\e[31mred\e[0m \e[1mbold\e[0m \e[38;2;0;200;0mgreen\e[0m \xe6\x97\xa5\xe6\x9c\xac \xf0\x9f\x91\x8d\n'` (the line of X-3, with its wide characters and its emoji written as bytes, for a keyboard that cannot type them), and `seq 1 200`. Type `echo half` and do not press Return. Reattach. Then type ` done` and press Return, without clicking first, scroll up to the top, and run `stty size` before and after another Reattach. | The screen is as before: the colours, the wide characters and the emoji, the cursor behind `half`. The log says the repaint matches. The typing goes into the terminal, and `half done` is printed. The scrollback holds the same lines as before, up to the same first one. `stty size` prints the same both times. |
| X-50 | Run `seq 1 500 \| less` and press Space twice. Reattach. Scroll with the keys and the wheel, then press `q`. | The same page of `less` as before, and it still scrolls. After `q` the screen from before `less` is back, with the prompt under the command, and the scrollback above it. |
| X-51 | Run `vim -u NONE -N`. Enter `:set mouse=a number`, `:let &t_SI="\e[6 q"` and `:let &t_EI="\e[2 q"`. Press `i`, type three lines, and Reattach while still inserting. Type on, press Esc, click on the first line, then enter `:q!`. | The same text and line numbers as before, and the cursor is still a bar. The typing is inserted where the cursor was. After Esc the cursor is a block again. The click moves the cursor to the first line. After `:q!` the screen from before is back, and the cursor has the shape it had before `vim`. |
| X-52 | Run `claude`, give it a prompt and wait for the answer. Type a line and press ⇧↩ and a second line, without sending. Reattach. Then repeat X-18: another ⇧↩, a paste of a few lines, the wheel, Esc, and a prompt that is sent. | The conversation, the input box with its two lines, the tab's dot, the Claude logo on the workspace and the tab's title are as before. ⇧↩ makes a new line and does not send, the paste arrives whole, the wheel scrolls the conversation, Esc does what it did before, and the prompt gets its answer. |
| X-53 | Run `printf '\e[?2004h\e[?1000h\e[?1006h\e[?1h'; cat -v`. Paste a word, click in the terminal and press ↑. Reattach, and do the three again. Press ⌃C and run `printf '\e[?2004l\e[?1000l\e[?1006l\e[?1l'`. Then, with a second tab open, run `printf '\e[>1u'; cat -v`, press Esc and ↑, Reattach, and press them again. ⌃C does not end this `cat`: with the flag on it arrives as `^[[99;5u`. Run `pkill -x cat` in the second tab, and `printf '\e[<u'` in the first. | In the first part, both times the same: the word between `^[[200~` and `^[[201~`, the click as `^[[<0;…M` and `^[[<0;…m`, and ↑ as `^[OA`. In the second part, both times: Esc as `^[[27u` and ↑ as `^[[A`. The terminal still knows after the Reattach how the program wants to be typed to. After the last `printf`, ⌃C and Esc are what they were. |
| X-54 | Press ⌘K, run `for i in $(seq 1 450); do echo $i; sleep 0.02; done`, and Reattach three times in the nine seconds it prints. When it has ended, copy the terminal's text, with the mouse from `1` to `450` or all of it with ⌘A, and run `diff <(pbpaste | grep -x '[0-9]*') <(seq 1 450) && echo SAME` in another tab: the `grep` keeps the lines that are a number and nothing else, so the command lines that ⌘A copies too do not count. Then run `sh -c 'seq -f %.0f 1 3000000; echo LAST'` and Reattach three times while it prints. | `SAME`: around each Reattach no number is twice in the terminal and none is missing. The scrollback keeps about 500 lines, so the short loop is what can be checked line by line. With the long one the numbers go on after each Reattach, the window stays responsive, and `3000000` and `LAST` are the last lines above the prompt. The log has a line for each Reattach. |
| X-55 | At a prompt, Reattach ten times in a row. Then type `echo still here` and press Return. Check the shell count, and Hangar's memory in Activity Monitor before and after. | Ten lines in the log, each saying the repaint matches. The text is typed and printed. The shell count is what it was, and the memory has not grown by more than a few megabytes. |
| X-56 | With two tabs, run `sleep 5; printf '\e]2;MT title\a'; sleep 5` in one and Detach at once. Then run `claude` in the other tab, give it a slow task, Detach, and select the first tab. | The tab's area reads "Detached. Reattach Tab shows it again." on the terminal's background. The tab strip stays, with the tab selected. Five seconds later the tab and the window are called "MT title". Claude's tab keeps its blue dot while it works, and gets the green dot and its sound when it is done, as in A-12: the session tells, without a view. |
| X-57 | Run `sleep 4; printf '\e[c\e]11;?\a\e[6n\e_Gi=31,s=1,v=1,a=q,t=d,f=24;AAAA\e\\\e[?2048h\e[?2048l\eZ'; sleep 4; cat -v`. Detach within the first four seconds, Reattach ten seconds later, press Return and ⌃D. | Six answers, each once: `^[[?65;…c`, `^[]11;rgb:…^[\`, a cursor position `^[[…R`, `^[_Gi=31;OK^[\`, a size report `^[[48;…t`, and `^[[?65;…c` a second time, for `\eZ`. Without a view the headless terminal gives all of them. |
| X-58 | Run `sleep 3; seq 1 50; echo fifty`, Detach within three seconds, wait five, Reattach. Then run `sh -c 'seq -f %.0f 1 3000000; echo LAST'`, Detach while it prints, wait half a minute, Reattach. | The fifty numbers and `fifty` are there, with the prompt under them. After the second Reattach `3000000` and `LAST` are the last lines above the prompt: a shell that prints into a tab without a view is not held back. |
| X-59 | With two tabs, run `sleep 300` in one and Detach. Press ⌘W, and click "Cancel". Press ⌘Q. Check `pgrep -l sleep` and the shell count. Launch. | The alert of ⌘W names `sleep`, as in K-2. After "Cancel" the tab is still there, detached. ⌘Q asks nothing: quitting leaves a tab's session running, detached or not. After the quit the `sleep` and both sessions are there, and the shell count is 2. At the launch both tabs come back with a view, the `sleep` still running: that a tab was detached is not kept. |
| X-60 | With two tabs, run `sleep 3; exit` in one and Detach at once. | Three seconds later the tab closes, and the other tab has the keyboard, as in S-5. |
| X-61 | With two workspaces, and two tabs in the first, so that a tab can be dragged out of it, Detach a tab of the first that runs `top`. Select another tab and come back, select the other workspace and come back. On macOS 27, drag the tab to the other workspace's row, select that workspace and the tab, and Reattach. | The tab reads "Detached" each time it is selected, and the other tabs show their terminals. After the drag it is the last tab of the other workspace, still detached, and "Reattach Tab" is available there. After the Reattach `top` is on screen, still updating. |
| X-62 | Run `seq 1 100`, press ⌘F and type `5`. Detach, and open the Edit menu's Find submenu. Press ⌘K. Reattach, and press ⌘F. | The find bar closes with the Detach, and "Find…" and "Use Selection for Find" are greyed out while the tab is detached. After the Reattach the screen and the scrollback are empty but for the prompt at the top: ⌘K reached the tab without a view. ⌘F opens an empty find bar. |
| X-63 | Run `seq 1 100` and a command that prints a line longer than the window is wide. Detach, make the window narrower and less tall, Reattach, and run `stty size`. | The terminal fills the window, with the long line wrapped at the new width. `stty size` prints the rows and columns of the window as it is now. |
| X-64 | Run `printf '\e]11;#ffd0d0\a'`. Reattach, and ask `\e]11;?\a`. Then Detach, switch the system between light and dark appearance, with a theme for each or with no theme, and Reattach. | After the first Reattach the terminal is still pink, and the answer is `rgb:ffff/d0d0/d0d0`: a colour a program set comes over. After the second the terminal has the colours of the new appearance, as in C-1, and the pink is gone. |
| X-65 | Add `metal-renderer = true` and launch. Repeat X-49 and X-56. | As in those cases: the fresh view draws with Metal, with the same font, colours and cursor, nothing goes blank, and the note of a detached tab shows. |
| X-66 | Press ⌘F and type a letter. Reattach, and type `ls`. Press ⌘F again, Detach, type `x`, Reattach, and type `pwd`. | The find bar closes with the Reattach, and `ls` goes into the terminal. With the Detach the bar closes too, and `x` goes nowhere: it is not typed into the shell. After the Reattach `pwd` goes into the terminal, without a click. |
| X-67 | In two tabs on the relay, run `python3 -c "print('x' * 300)"` and `printf '%*s\xe6\x97\xa5\xe6\x9c\xac\xe8\xaa\x9e\n' $(( $(tput cols) - 3 )) ''`, which prints three wide characters across the right edge. Reattach one of them. Then make the window narrower, and wider again. | Both tabs show the same at every width: the long line is one line that wraps at the window's edge, and no wide character is cut or doubled. |
| X-68 | Run `tput civis; printf '\e[3;10r\e[3;1H'; sleep 5; seq 1 30; sleep 5; printf '\e[r'; tput cnorm`, and Reattach within the first five seconds. | No cursor shows during either sleep. The numbers scroll in lines 3 to 10 only: the two lines above and everything below line 10 stay as they were. After the command the cursor is back. |
| X-69 | In a tab on the relay run `echo marker69`, then Detach the tab, quit with ⌘Q and launch. | The tab comes back with a terminal view, like every other tab: that a tab was detached is not kept. What the view shows is the tab's session as it is by then, so `marker69` and the prompt are there, and the shell is the one from before the quit (X-100). Only a tab whose session is gone by the launch gets a fresh shell (X-106), as every tab does without the setting. |
| X-70 | Remove the relay line and do a fresh launch. Open the Window menu, and repeat X-42. | The menu has neither command. Everything else is as in X-42: no relay line in the log, and tabs as they were before the setting existed. |
| X-71 | Run `printf '\e[?1004h\e[?2048h'; cat -v` and Reattach. Then press ⌃C and run `printf '\e[?1004l\e[?2048l'`. | At the start `^[[I` and a size report `^[[48;…t`. With the Reattach `^[[O`, one size report with the same size, and `^[[I`: the fresh view says that it does not have the keyboard while it is painted, and that it has it once it is in the window. The view that went says nothing. Nothing else is sent. |
| X-72 | Run `python3 -c "print('x' * 300)"`, then `vim`. Make the window wider, Reattach, and enter `:q`. Do the same in a second tab without the Reattach. | `vim` fills the wider window after the Reattach. After `:q` both tabs show the same: the long line wraps at the new width. The log line of this Reattach says the repaint matches. |
| X-73 | Run `printf '\e[?1004h'; cat -v`. Detach, wait five seconds, and Reattach. Then press ⌃C and run `printf '\e[?1004l'`. | The line reads `^[[I`, `^[[O`, `^[[O`, `^[[I`. The first is from the start. The second came with the Detach, from the headless terminal: the view that goes is closed before it gives up the keyboard, and says nothing. The last two came with the Reattach, as in X-71. A program that listens for the focus is told that it is gone when its tab is detached. |
| X-74 | Reattach, Detach and Reattach as fast as the keys allow, with keys given to both commands. Then Detach and Reattach at once. Type `echo here`. | Both times the tab ends with a terminal, which takes the typing: what was asked for last holds. The log has one line for each view that took over, each saying the repaint matches. |

### The session protocol

What only the protocol between the window and a tab's session changes (#58), beyond
the cases above, which all pass through it too.

| ID   | Steps                                                                                   | Expected                                                                                   |
|------|-----------------------------------------------------------------------------------------|--------------------------------------------------------------------------------------------|
| X-75 | Do a fresh launch with the setting on, and press ⌘T. Read the log. Then ask `\e[>q` (X-10) in one of the tabs. | For each of the two tabs the log has the "runs in a session of its own" line and one "The session speaks protocol 1, with SwiftTerm+…" line. The text after "with" is the answer to the question, between `^[P>\|` and `^[\`, and it ends in a commit: `SwiftTerm+` and twelve hexadecimal digits, not "unknown" and not `SwiftTerm:` alone. The colon at its end is SwiftTerm's own: its answer always ends in one (`Terminal.swift` 5972–5995 at `6d86d9f`), and the two ends compare the text as it is. |
| X-76 | Run `seq 1 300000 \| pbcopy`. Run `cat > /tmp/paste.txt`, paste with ⌘V, and press ⌃D on an empty line once the paste is through. Run `wc -l /tmp/paste.txt`, then `rm /tmp/paste.txt`. | The terminal echoes the paste, which takes a while: wait until the numbers stop running before ⌃D. Then `300000`: a paste of two megabytes, more than one frame holds, arrives whole and in order. |
| X-77 | Note the shell count and Hangar's memory in Activity Monitor. Press ⌘T twenty times, wait for the last prompt, and close the twenty tabs with ⌘W. Note the memory. Do the twenty tabs a second time, and check the shell count (by the line for sessions in the conventions), the memory and `pgrep -l zsh`. | The shell count is what it was at the start, and no shell of a closed tab is left. The memory levels off after the first round, and a second round adds nothing. From a fresh launch the app keeps some 30 to 40 MB after the first twenty tabs (113 MB before, 150 MB after, when it was measured), and is no higher after the second twenty. The log has an "ended" line for each closed tab. |
| X-78 | In a release build, run `time sh -c 'seq -f %.0f 1 3000000'` in a tab on the relay. Do the same in a release build of the commit before the protocol, `504e0bb`, with the setting on. | `3000000` is the last line in both. Record both times. With the protocol it is not slower by more than a tenth. |
| X-79 | With two tabs, one on the relay and one opened without the setting (X-29), run in each, as one line: `sh -c 'printf "\e]7501;state=blocked:app=test\a"; kill -9 $$'; sleep 20`. Select the other tab meanwhile, so the dot shows, come back, and press Return twice while the `sleep` runs. When the prompt is back, press Return once more. | Both tabs do the same. The orange dot comes at once and stays through the `sleep`, also after the two Returns: the shell is not at its prompt, so the status of the program that was killed is kept. The Return at the prompt takes the dot away within a second (A-9). A tab on the relay knows that `sleep` has the terminal though `sleep` prints nothing. |
| X-80 | With two tabs, enter `sleep 1; cat` in one and press ⌘W two seconds later. Click "Cancel", press ⌃C. Then enter `sleep 10; cat`, wait twenty seconds, and press ⌘W. Click "Cancel", and press ⌘K. Then ⌃C, and ⌘K again at the prompt. | Both alerts name `cat`, and not `sleep` or a number: the session goes on looking at its shell after the last output, so a program that starts later and prints nothing is known, within about as long again as the shell had been quiet and within seven seconds at most. ⌘K clears the screen while `cat` runs, and no `^L` shows: nothing is typed into a program. At the prompt it clears, and the prompt comes back (E-10, E-12). |

### The session process

What changes because a tab's session is a process of its own (#59), beyond the cases
above, which all run in one now. `kill` a session process only by its pid, as these
cases say, and never by name: `pkill -x Hangar` would end the app, the daemon and every
session, also those of a Hangar that is not under test.

Since #79 the process is Hangar's own program, `…/Hangar session serve <socket>`, and the
daemon's child: where a case below says "its session process", that is what `ps` shows.

| ID   | Steps                                                                                   | Expected                                                                                   |
|------|-----------------------------------------------------------------------------------------|--------------------------------------------------------------------------------------------|
| X-81 | Do a fresh launch with the setting on, and press ⌘T. Read the log. Run `pgrep -lf "session serve"`, then `ps -o ppid= -p <pid>` and `pgrep -lP <pid>` for each pid it prints, then `pgrep -lP "$(pgrep -nf 'Hangar\.app/Contents/MacOS/Hangar( -\|$)')"`, `ls -la "${TMPDIR}hangar-debug/"` and `grep -A3 session /tmp/hangar-scratch/layout.json`. | For each of the two tabs the log has "runs in a session of its own", "The session ‹id› of … was started, process N" and "The session speaks protocol 1". Each session also wrote "The session listens on …" and "The window speaks protocol 1 to 1 with SwiftTerm+…, and version 1 is spoken" (category `Session`), and the log has "A session was started by the daemon on …" for each (category `Daemon`). There are two `…/Hangar session serve` processes, with the pids the log names. Each has the daemon (`Hangar daemon`) as its parent and one `zsh`. The app has no child: neither a session nor a shell. The folder is `drwx------` and holds two sockets, `srw-------`, named by the ids the log and `layout.json` have under `session`, beside `"folder" : "hangar-debug"`, and the daemon's socket, `daemon`. |
| X-82 | With two tabs at their prompts, note the pid of one tab's session (the log names it when the tab opens) and press ⌘W in that tab. Then run `ps -p <pid>` and the lines of X-81. | The tab closes at once. Within three seconds its session process and its `zsh` are gone, with its socket, and the other tab's are there. The app's log has "The connection to a tab's session ended", and no "was lost" and no "cannot be read". The session's own log says how it ended: "The window let go of the session", then "The shell ended, and no window is connected: the session ends" or "The window is gone, and no shell runs: the session ends". The app logs no status: the session is not its child. |
| X-83 | Type `exit` in a tab on the relay, with a second tab open.                              | The tab closes and its neighbour has the keyboard (X-26). Its session process is gone within three seconds, with its socket, and its own log says "The window is gone, and no shell runs: the session ends". |
| X-84 | Moved to X-100: quitting leaves the sessions running.                                   | See X-100. Before #57 nothing was left ten seconds after a quit.                           |
| X-85 | Moved to X-101: killing the app leaves the sessions running.                            | See X-101. Before #57 an app that was killed left no session process behind.               |
| X-86 | With two tabs on the relay, run `printf '\e]7501;state=working:app=test\a'; sleep 300` in one and note its session's pid. From another terminal: `kill -9 <pid>`. Then type in that tab and press Return, select the other tab and type there, press ⌘W in the first tab, and press ⌘T. | The first tab stays open and shows, under what it showed before: "This tab's session ended unexpectedly. Close the tab and open a new one." Its blue dot goes. Typing in it does nothing, and the app goes on running. The log has, as an error, "The connection to a tab's session was lost". The app logs no signal: the session is not its child. Window ▸ Reattach Tab and Detach Tab are greyed out on that tab. Its socket's file stays in the folder until the next launch that looks for it, or until you remove it. Its `zsh` and its `sleep` are gone within ten seconds. The other tab works as before. ⌘W closes the first tab without asking. ⌘T opens a tab that works, with a new session. |
| X-87 | Run `sleep 300` in a tab on the relay and note its session's pid. From another terminal: `kill -TERM <pid>`. Then `pgrep -l sleep` and `pgrep -lf "session serve"`. | The tab shows the same line as in X-86 and stays open. Its session process, its shell and its `sleep` are gone within five seconds, and so is its socket. The session's log has "Signal 15 arrived: the session ends, and its shell with it". The app's log has "The session ended the connection (terminated)", and no status. |
| X-88 | Changed by #79: the app holds no `hangar-session` to rename, and a session is the app's own program. With one tab on the relay running `sleep 300`, quit. Run `ls <the app>/Contents/MacOS`. Then turn Hangar off under Background App Activity, launch, and press ⌘T. Turn the switch on again. | The folder holds the app's program alone, a stub whose code is in `Contents/Frameworks/HangarKit.framework`: no `hangar-session`. The tab that was there reattaches, with its `sleep`. The new tab works, its session started by the app itself (X-156): a tab on the relay still has a session when the daemon cannot be used. |
| X-89 | In a tab on the relay, run `echo before`. Detach the tab (Window ▸ Detach Tab), note its session's pid and `kill -9 <pid>`. Then Reattach. Do the same in another tab, but Reattach first and kill after. | The first tab gets a view at once, without a Reattach, which shows the line of X-86 and nothing else: its screen went with the session. Reattach is greyed out on it. The second tab keeps the view it was reattached with, shows `before` and the line below it, and Reattach and Detach are greyed out. Neither tab can be typed in, both close with ⌘W without a question, and the app goes on running. |
| X-90 | In a tab on the relay, run `printf "\e[1'z"`, then `echo ok`.                           | `ok` is printed, and the log has no "cannot be read" line. SwiftTerm prints a line of its own for that sequence, to standard output: in a session process that goes where errors go, and not in between the frames of the protocol. |
| X-91 | Repeat X-78 for the socket: in a release build, run `time sh -c 'seq -f %.0f 1 3000000'` in a tab on the relay, three times. Do the same in a release build of the commit before sessions outlived the app, `8ad0fe5`, with the setting on, where the session was reached over two pipes. | `3000000` is the last line in both. Record the times. A session over a socket that is slower by more than a quarter is a finding. |
| X-92 | Repeat X-30 and X-76 in a tab on the relay, with Activity Monitor showing Hangar and the tab's session process, which is named Hangar too: tell them apart by their pids. | `seq` ends with `1000000`; `yes` stops within a second of ⌃C, and while it runs neither process sits at a whole core for longer than the output lasts; the paste of two megabytes arrives whole. The memory of neither process keeps growing. |
| X-93 | Repeat X-77: twenty tabs with ⌘T, closed with ⌘W, twice. Before closing the first twenty, run `pgrep -f "session serve ${TMPDIR}hangar-debug/" \| wc -l` and, for one of them, `ps -o rss= -p <pid>`. After each round, run the count again, and `ls "${TMPDIR}hangar-debug/" \| wc -l`. | Twenty-one sessions with the twenty tabs open, and the number from before the round after each: none is left behind, and the folder holds one socket for each session, beside `daemon`. Record the memory of one session process, in megabytes. All twenty prompts come without the window stalling while ⌘T is held. |
| X-94 | In a tab on the relay: repeat X-24 (`sleep 300`, ⌘W, the alert) and X-80 (`sleep 1; cat`). Then `cd /tmp` and press ⌘T. Then run `claude` in a tab, give it a task, and `/exit`. | The alerts name `sleep` and `cat`: the app asks the system about the pids its session process reports. The new tab starts in `/private/tmp`. Claude Code's logo and its dots come and go as in X-17. |
| X-95 | Launch the app from Xcode (⌘R, scheme "Hangar (scratch)"), with the setting on. Quit. Launch the same built app from Finder or with `open`. | Both ways each tab gets its session process and a prompt, and the log has no "could not be started". In a tab started from Xcode, `env \| grep -c DYLD_` prints 0: what Xcode injects into the app reaches neither the session process nor the shell. |
| X-96 | In a terminal, run `<the app>/Contents/MacOS/Hangar session`, then the same with `stdio` after `session`, then with `start relative/path`, then with `connect /tmp/x` (in the terminal), and `echo $?` after each. Then `<the app>/Contents/MacOS/Hangar daemon --bogus; echo $?` and `… Hangar agent bogus; echo $?`. | The first four print the usage of a session's program, which begins `usage: Hangar session start <session>` and names `serve`, `connect` and `end`, and exit with 64. No window opens. `connect` with a terminal on its standard input or on its standard output does nothing: frames are never read from a terminal, nor written to one. The last two print three lines, `usage: Hangar daemon [--socket <absolute path>]`, `Hangar agent status\|unregister` and `Hangar session start\|serve\|connect\|end <session>`, and exit with 64. |
| X-97 | For a release build: `codesign --verify --deep --strict Hangar.app`, `codesign -dvv Hangar.app`, `codesign -d --entitlements - Hangar.app`, `ls Hangar.app/Contents/MacOS Hangar.app/Contents/Frameworks Hangar.app/Contents/Library/LaunchAgents`, `size -m Hangar.app/Contents/MacOS/Hangar \| grep oslog` and `plutil -p Hangar.app/Contents/Library/LaunchAgents/*.plist`. | The first prints nothing and exits with 0. The signature has `flags=0x10000(runtime)`. The entitlements list `com.apple.security.automation.apple-events`, `device.audio-input`, `device.camera`, `personal-information.addressbook`, `personal-information.calendars` and `personal-information.photos-library`. `MacOS` holds `Hangar` alone: no `hangar-session`. `Frameworks` holds `HangarKit.framework` and the frameworks of HangarRelay and SwiftTerm, and `size` finds no `__oslogstring` in the program: the code, and every line it logs, is in `HangarKit`. `LaunchAgents` holds `com.secfolder.Hangar.daemon.plist` alone, with `BundleProgram` `Contents/MacOS/Hangar`, `ProgramArguments` `Hangar`, `daemon`, and `AssociatedBundleIdentifiers` `com.secfolder.Hangar`. A debug build holds `com.secfolder.Hangar.debug.daemon.plist` alone. |
| X-98 | In a tab on the relay, run `ls`, then `vim`, type a few lines, and enter `:set mouse=a`. Note the tab's session pid and, from another terminal, `kill -9 <pid>`. Then click in the terminal and turn the wheel. In a second tab, run `ls`, then `printf '\e[?25l\e[?1047h\e[5;1Hon the other screen'; sleep 300`, and kill that tab's session the same way. | `vim`'s screen is gone, and the shell's screen from before it is back: the `ls` and the `vim` command, and under them the line of X-86, in the terminal's own colors, not in `vim`'s. Clicking and scrolling type nothing and move the scrollback as in a tab at its prompt: the view no longer reports the mouse. In the second tab the other screen is gone too, and the line can be read, with nothing written across it and the cursor showing: that program took the screen without saving the cursor, so the line stands near the top, under the first row of what the shell had shown, and the rows below it are blank. |
| X-99 | Run `head -c 15000000 /dev/urandom \| base64 -b 76 \| pbcopy`, which copies twenty megabytes of text. In a tab on the relay run `stty -echo; cat > /tmp/paste.txt; stty echo`, paste with ⌘V, and wait until `ls -l /tmp/paste.txt` from another terminal stops growing, a few seconds. Press ⌃D, run `pbpaste \| cmp - /tmp/paste.txt` and `echo here`, then `rm /tmp/paste.txt`. | `cmp` prints nothing: the paste arrived whole. `here` is printed, in the same tab with the same session process: one send larger than what may wait to be sent does not lose the session. The log has no "is given up" line, and the tab does not read "ended unexpectedly". |

To run again with the session process, because they pass through it: the cases of this
section above, at least X-1, X-7, X-10, X-24, X-29, X-30, X-42, X-48, X-49, X-55 to
X-59, X-64, X-65 and X-70 to X-80; Reattach and Detach in full, where every Reattach
must still say "matches" in the log, with `experimental-relay-compare = true` in the
config: without that line the log says "The repaint was read (N bytes, in M ms)" and
compares nothing; S-10; and S-17 on a real Mac, where the question about the
microphone must name Hangar (X-124).

### Sessions that outlive the app

What changes because a tab's session is not the app's child (#57), and since #79 the
child of Hangar's daemon: quitting leaves it running, and the next launch connects to
it again and paints the tab as it is by then.
A session that is gone by then is replaced by a new one, and a Claude Code session is
resumed in it as in a tab on the old view. Closing a tab still ends its session.

Before you start:

- The setting is on unless a case says otherwise, and every case starts from a fresh
  launch as the conventions say it for this setting. End each case the same way.
- "Count the sessions" is `pgrep -f "session serve ${TMPDIR}hangar-debug/" | wc -l`,
  and "the pids" are what `pgrep -lf "session serve"` prints.
- "Launch" after a quit is a launch that keeps the layout: the scratch scheme again,
  without removing `/tmp/hangar-scratch`.
- Since #79 a session is the daemon's, and macOS no longer ends it with the app: Force
  Quit leaves the sessions running, the Dock offers no "Stop Running in Background",
  and turning Hangar off under Background App Activity stops the daemon and leaves the
  sessions that run (X-108 to X-110, changed, and Background sessions). A session the
  app started itself, because the daemon could not be used, still ends as before #79.
  Leave the switch on when you are done.

| ID    | Steps                                                                                  | Expected                                                                                   |
|-------|----------------------------------------------------------------------------------------|--------------------------------------------------------------------------------------------|
| X-100 | Open three tabs on the relay: run `sleep 300` in one, `top` in one, and `for i in $(seq 1 200); do echo $i; sleep 1; done` in one. Note the pids. Press ⌘Q. Count the sessions. Launch after 20 seconds, and visit every tab. | No question comes before the quit: nothing runs in a tab on the old view. The count is 3 after the quit. Each tab comes back with its screen and its scrollback, also the two that are not selected; the numbers went on while Hangar was closed, by about twenty; `top` redraws; the pids are the same. The log has "was found, process N" for each and one "The repaint was read" line each, at launch, and no "runs in a session of its own". |
| X-101 | The same three tabs. From another terminal: `kill -9 "$(pgrep -nf 'Hangar\.app/Contents/MacOS/Hangar( -\|$)')"`. Count the sessions. Launch. | The same as X-100. Each session's log has "The connection to the window ended" and "No window is connected: the shell runs on". |
| X-102 | The same three tabs. `kill -SEGV "$(pgrep -nf 'Hangar\.app/Contents/MacOS/Hangar( -\|$)')"`, and dismiss the "quit unexpectedly" dialog. Launch. | The same as X-100.                                                              |
| X-103 | Run `claude` in a tab on the relay and give it a task that takes a minute. Quit while it works. Launch. | Claude Code is there, at work or done. Nothing was typed into it: no `claude --resume` on screen or in its input. The dot and the logo are back within seconds. |
| X-104 | Run `claude` in a tab, give it a task, and quit. Wait until the task must be done. Launch with another tab selected. | The tab is marked as if Hangar had been open: the dot of a program that finished, and the mark on its workspace. No sound at the launch. Selecting the tab takes the mark away. The same with a task that ends in a question: the tab asks for input, in silence. Then quit and launch again, twice: once after having selected the tab, and once without. After having looked, the tab is not marked again, at this launch and at every later one: what the person has seen is no news. Without having looked, it is marked again. A tab that asks for input is marked at every launch, for as long as it waits. `layout.json` has `"seen" : "done"` under the tab's `session` once the tab was looked at. |
| X-105 | Run `claude` in a tab, give it a prompt, then `/exit`. Quit. Launch.                   | A plain shell as it was left, with nothing typed. After the next save, `/tmp/hangar-scratch/layout.json` has no `claude` entry for the tab. |
| X-106 | A tab on the relay with `claude` and a prompt. Quit. From a terminal, find the session's shell (`pgrep -lP <session pid>`) and `kill -HUP` it. Count the sessions. Launch. | The session and its socket were gone before the launch. The tab gets a new session in the same folder, with no line about a lost session, and `claude --resume <id>` is entered once at its first prompt. The log has "is gone" and then "was started". `layout.json` has a new id under `session`. |
| X-107 | Two tabs on the relay. Quit. `kill -9` one session. `ls "${TMPDIR}hangar-debug/"`. Launch. | Before the launch the folder still has both sockets. The killed tab gets a new session and a prompt, the other reattaches with what it showed. The stale socket file is gone, and the folder has two sockets. |
| X-108 | Changed by #79. Three tabs, one running `sleep 300`. Open the Force Quit window (⌘⌥Esc), choose Hangar and force quit it. Count the sessions and `pgrep -l sleep`. Launch. | The count is 3 and the `sleep` runs: a Force Quit ends the app and leaves the daemon and its sessions. No session logged "Signal 15 arrived". Every tab reattaches as in X-100, with the same pids. (Before #79 every session ended. A session the app started itself, X-156, still does.) |
| X-109 | Changed by #79. The same tabs. Quit. Look at the Dock, and right-click where Hangar's tile was. Count the sessions. Launch. | No tile and no dot is left for Hangar after the quit, so nothing offers "Stop Running in Background". The count is 3, and every tab reattaches. |
| X-110 | Changed by #79. System Settings ▸ General ▸ Login Items & Extensions ▸ Background App Activity: turn Hangar off. With the same tabs, quit. Count the sessions after 5 seconds. Launch. Turn the switch on again. | The daemon is gone at once (`pgrep -f "Hangar daemon"` prints nothing, `Hangar agent status` says "requires approval"). The three sessions run on, with parent 1, through the quit, and every tab reattaches at the launch. Record it if they end instead: that was seen on the VM alone. The sidebar has the warning of X-156 until the switch is on again. |
| X-111 | With a tab on the relay at work (`top`), delete its socket's file. Type in the tab. Quit, wait a minute, launch. Then the same with the whole folder `$TMPDIR/hangar-debug` deleted, and once with `kill -USR1 <session pid>` right after deleting. | The tab works without its socket's file. The socket is back within 45 seconds of the quit, or at once after the signal, with its folder (session log: "The socket was gone and is made again"). The tab reattaches at the launch, with the same pid. |
| X-112 | Quit with sessions running. Move the built app aside, delete it, and move another build of the same branch in (build again into another folder first; do not copy over the app). Launch. | Every tab reattaches. `ps` shows the old sessions, whose program is gone from the disk. A new tab starts a session from the new build, by a daemon of the new build: the log says that the daemon was another build and was asked to start again (X-158). With `experimental-relay-compare = true`, a Reattach says "matches", or "was not compared" when the two builds differ in SwiftTerm or in the paint. |
| X-113 | Launch without the setting, open a tab and run `sleep 300` in it. Add the setting, press ⇧⌘, and ⌘T, and run `sleep 300` in the new tab. Press ⌘Q. | "Quit Hangar?" names one `sleep`. After "Quit" the old-view shell and its `sleep` are gone, and the session with its `sleep` is there. At the launch the old-view tab has a fresh shell, and the session tab its `sleep`. |
| X-114 | Without the setting, and with the agent not registered (`Hangar agent unregister`): do a fresh launch, open tabs, quit, launch. | No `session serve` process and no `Hangar daemon` at any time, `Hangar agent status` still says "not registered", no notification about background activity, no question about the local network, no folder `$TMPDIR/hangar-debug` made, fresh shells after the launch: as before #57. |
| X-115 | With two tabs on the relay, start a second copy of the same build on the same layout: `open -n --env HANGAR_HOME=/tmp/hangar-scratch <the app>`. Then close one such tab in the first copy. | In the first copy, each tab on the relay says "This tab's session is now shown in another Hangar. Closing this tab leaves it running." under what it showed; Reattach and Detach are greyed out there. The second copy shows both tabs and works. Closing the tab in the first copy asks nothing and leaves its session: the count stays 2, and the tab still works in the second copy. |
| X-116 | In a tab on the relay and in a tab on the old view: `python3 -c 'import signal; print(signal.getsignal(signal.SIGHUP), signal.getsignal(signal.SIGTERM), signal.getsignal(signal.SIGUSR1))'`. | `Handlers.SIG_DFL` three times, or `0 0 0`, the same in both tabs: a program in the shell did not inherit an ignored hangup, SIGTERM or SIGUSR1 from its session, which ignores all three. (`ps` on macOS has no column for ignored signals.) |
| X-117 | By hand, in a terminal: `<the app>/Contents/MacOS/Hangar session start "${TMPDIR}hangar-debug/x1"; echo $?`. `ps -o pid=,ppid= -p <the pid it printed>`, and again after 40 seconds. Then `start` with a path of 104 bytes, and `start` on the socket of a tab that is open, and look at that tab. | A pid and 0. The process is there, `…/Hangar session serve …`, with parent 1: started by hand, it is nobody's child. After 40 seconds it is gone, and so is the socket: nobody connected (session log: "No window came, and no shell was started: the session ends"). The long path gives 64 and "the socket's path is 104 bytes long, and at most 103 fit". The open tab's socket gives 73 and "a session listens there already", and the tab goes on working. |
| X-125 | By hand: `mkdir -m 755 /tmp/hangar-x125`, then `<the app>/Contents/MacOS/Hangar session start /tmp/hangar-x125/s; echo $?; ls -ld /tmp/hangar-x125`. Then `chmod 700 /tmp/hangar-x125` and the same `start`. End that session with `kill -TERM <pid>` and remove the folder. | The first `start` gives 69 and says that the socket's folder can be used by others and is left as it is, and the folder is still `drwxr-xr-x`: a session never changes a folder it did not make. With the folder the person's alone, `start` prints a pid and 0. |
| X-118 | `<the app>/Contents/MacOS/Hangar session connect <the socket of an open tab> < /dev/null \| xxd \| head`, and the same in a terminal without the redirections. Then `connect` on a path nothing listens on, with `< /dev/null`, and `echo $?`. | Frames, beginning with the session's `hello` as JSON. If the bridge stays connected for a moment, the tab in the app says that its session is now shown in another Hangar: a second connection takes a session from its window, also one that says nothing. In a terminal: the usage, and 64. On no socket: "no session listens on …" and 69. |
| X-119 | With sessions running, quit, remove the setting from the config, and launch. Press ⌘T. | The tabs that ran in sessions reattach as in X-100; the new tab is on the old view; Reattach Tab is in the Window menu while a session tab is open, and greyed out on the new tab. |
| X-120 | Twenty tabs on the relay, each after `seq 1 5000`. Quit, launch. Read the log's times. | Record the time from the first "was found" to the last "The repaint was read" line, the bytes and the milliseconds those lines name, and whether the window stalls. |
| X-121 | Changed by #79. After a quit with sessions running: look at the Dock, Notification Centre, System Settings ▸ General ▸ Login Items & Extensions, and Activity Monitor. | No Dock tile and no dot for Hangar, and no "Stop Running in Background". Record whether a notification "App Running in Background" comes. Under Background App Activity there is one row for Hangar, "Running in background", with its switch on. Activity Monitor has a row named Hangar for the daemon and one for each session. |
| X-122 | Put `window-save-state = never` in the config beside the setting, launch, open two tabs on the relay, and quit. Count the sessions, and read the log. | No session is left within a few seconds, and the folder has no sockets: without a layout nobody would find them again, so quitting ends them. The app's log has "The session ‹id› was told to end, process N" for each, as a notice, and no error for it: an end the app asked for is none. (After a Force Quit or a `kill -TERM` by hand, the same end is logged as an error, "The session ended the connection (terminated)", X-87.) |
| X-123 | A tab on the relay in a debug build, running `sleep 300`. Quit. Launch a release build on the same layout (`HANGAR_HOME=/tmp/hangar-scratch`), and press ⌘T. | The tab reattaches to the session in `hangar-debug/`, with its `sleep`. The new tab's session is in `$TMPDIR/hangar/`. `layout.json` names each tab's folder. End both kinds of session afterwards, each by its folder's pattern. |
| X-124 | On a real Mac: quit and launch, then use the microphone from a program in a reattached tab (S-17). | The question names Hangar, with "A program running in Hangar would like to use your microphone.", once, and the answer holds in every tab: since #79 the session answers for itself as Hangar's own program, also after the app that asked for it is gone. If it names nobody, or the program is denied without a question, record what was seen (X-166). |

To run again, because they pass through what changed: X-1 to X-80, Reattach and Detach
in full, X-86 to X-89, X-93, S-10, and P-1, P-2, S-9, the K-cases on quitting and A-42
to A-52 both ways, as the Restoring section says.

### Background sessions: the daemon

What changes because the sessions on this Mac are started by Hangar's daemon, a launch
agent, and are Hangar's own program (#79): a session lives through a Force Quit, and a
program in it keeps Hangar's privacy permissions after Hangar has quit. `docs/background-sessions.md`
says it for the person, and `docs/server-research.md`, section 12.10, how it is built.

Before you start:

- The scratch scheme, with `experimental-relay = true` in `/tmp/hangar-scratch/config`,
  and every case from a fresh launch as the conventions say it for this setting.
- "The app" is the built `Hangar.app`, and `H` its program,
  `<the app>/Contents/MacOS/Hangar`. "The label" is `com.secfolder.Hangar.debug.daemon`
  for a debug build, and without `.debug` for a release build.
- Find the three kinds of process with `ps -axo pid,ppid,command | grep '[H]angar'`: the
  app is the line that ends in `/Hangar`, or goes on with options that start with a
  dash when Xcode started it, the daemon `Hangar daemon`, a session
  `…/Hangar session serve <socket> --ready-fd N`. **Never `pkill -x Hangar` or
  `killall Hangar`.**
- Clean up after the section: quit the app, end the sessions with the conventions' line,
  `H agent unregister`, and leave the Background App Activity switch on.
- **Local Network.** Hangar has to be allowed under Privacy & Security ▸ Local Network
  for the cases about the network (X-150 to X-152, X-158): answer "Allow" in X-149, or
  turn its switch on.
  - **One copy.** macOS goes by the copy of the app that LaunchServices has registered.
    Before these cases, the Mac must have one build under the bundle identifier under
    test: `lsregister -dump | grep 'path:.*Hangar\.app'` (`lsregister` is in
    `/System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/`),
    `lsregister -u <app>` for every other one, and delete it. An older build that is
    still registered can be the one the system goes by, and the build under test is then
    refused, or asked about a second time with the system's own text.
  - **Check the rule, not the row.** In Settings every row is named "Hangar", there can be
    more than one, and they move when a switch changes. What a switch did is read from the
    system's rules: `sudo plutil -convert xml1 -o - /Library/Preferences/com.apple.networkextension.plist`
    has, for `com.secfolder.Hangar.debug`, `DenyMulticast` false when Hangar is allowed and
    true when it is switched off.
- **The probes** are programs that are not Apple's, which is what the system refuses:
  ```sh
  cp /usr/bin/ssh /tmp/ssh-copy && codesign --remove-signature /tmp/ssh-copy && codesign -f -s - /tmp/ssh-copy
  cc -o /tmp/netprobe netprobe.c        # ~/work/spikes/79/netprobe.c: one connect, and who answers for the program
  ```
  `<host>` is a machine on the Mac's own subnet that is not its gateway, which is always
  let through: on the QA VM `10.6.1.100`. `/tmp/ssh-copy -p 9 x@<host>` says "Connection
  refused" when the network is allowed and "No route to host" when it is not, and never
  logs in. `/tmp/netprobe <host> 22 both` prints "connected" or "No route to host", and
  the pid of the process that answers for it. Apple's own `ssh` and `curl` are let
  through either way, and prove nothing.
- The log: `/usr/bin/log show --last 5m --style compact --predicate 'subsystem == "com.secfolder.Hangar" AND (category == "Daemon" OR category == "Session" OR category == "Terminal")'`.

| ID    | Steps                                                                                  | Expected                                                                                   |
|-------|----------------------------------------------------------------------------------------|--------------------------------------------------------------------------------------------|
| X-147 | With the agent not registered (`H agent status`), launch, and let the first tab open. Then `H agent status`, `launchctl print gui/$UID/<the label> \| head -20`, the `ps` line, and the log. | Before: "not registered". One notification, "App Background Activity", says that Hangar can run in the background; nothing asks for approval. Afterwards "enabled". `launchctl` shows the service running, `program identifier = Contents/MacOS/Hangar`, managed by ServiceManagement. `ps` has `Hangar daemon` with parent 1 and `…/Hangar session serve <socket>` with the daemon as parent. Under Login Items & Extensions ▸ Background App Activity there is one row for Hangar, on. The log has "The agent was registered", "The daemon listens on …" and "A session was started by the daemon on …". |
| X-148 | Remove the setting from the config, `H agent unregister`, do a fresh launch, open tabs, quit. | `H agent status` says "not registered" throughout, no notification comes, and `ps` has no `Hangar daemon` and no session: whoever uses no sessions gets no agent (X-114). |
| X-149 | Before the first session ever on this build: `defaults delete com.secfolder.Hangar.debug localNetworkWasAskedFor`, and Hangar not yet listed under Privacy & Security ▸ Local Network. Launch with the setting, and let the first tab open. Answer "Allow". Quit, launch, ⌘T. | Within a few seconds of the first session macOS asks: "Allow “Hangar” to find devices on local networks?", with "A program running in Hangar would like to connect to devices on your local network." After "Allow", Hangar is listed under Local Network, on. Nothing asks again at the next launch or the next tab. If the question shows the system's own text instead of Hangar's, record it, with whether the Mac has more than one build of Hangar under this bundle identifier. The question comes only while macOS has no answer for Hangar: once it was answered, as on the QA VM, nothing makes it undecided again (`tccutil` does not cover the local network, and the switch under Privacy & Security only turns it off), so the case then needs a Mac, or a user account, that never ran this build. There, only the rest can be seen: nothing asks, at the first session and after. |
| X-150 | **The bug of #79.** In a session tab: `while :; do /tmp/netprobe <host> 22 both >> /tmp/x150.log; sleep 5; done`. Quit Hangar (⌘Q), wait 30 seconds, launch, and let the tab reattach. Stop the loop with ⌃C. In that tab and in a new one: `/tmp/ssh-copy -p 9 x@<host>`, and the same with `-o ConnectTimeout=5`. Read `/tmp/x150.log`, then remove it. | Every line of the log says "connected", before the quit, while Hangar was quit and after the launch, and names the same responsible pid throughout, the tab's session. `ssh-copy` says "Connection refused" all four times. Before #79 every line after the quit said "No route to host". |
| X-151 | The control for X-150: turn Hangar off under Privacy & Security ▸ Local Network, check the rule as "Before you start" says, run both probes in a session tab and in a tab on the old view, and turn it on again. | The rule of the build under test reads `DenyMulticast` true while off. "No route to host" from both probes in both tabs while it is off, at the next try, and "connected" and "Connection refused" again once it is on: the sessions use Hangar's own switch, as the app does. If the probes do not follow the switch, another rule decided: see "One copy". |
| X-152 | Three session tabs, one running the loop of X-150. Force quit Hangar (⌘⌥Esc). Launch. | The count stays 3 with the same pids, every tab reattaches, and the loop's log has no "No route to host". |
| X-153 | Quit with sessions running: once with tabs on this Mac only, once with a remote workspace open (#16). Look at the Dock and Notification Centre, now and after a minute, and run `lsappinfo list \| grep -A12 '"Hangar"'`. If the Dock's menu offers "Stop Running in Background", choose it and list the processes (`ps -axo pid,ppid,command \| grep -i hangar`: case-insensitive, to see `hangar-ssh` too). | With tabs on this Mac only: no tile and no dot for Hangar, and nothing offers "Stop Running in Background": the daemon and the sessions are outside the app's coalition. With a remote workspace, the dot stays while the shared SSH connection lives (`ssh: …/hangar-ssh/<digest> [mux]`, up to ten minutes after the quit, `ControlPersist=600`): the app starts it as its own child, so `lsappinfo` shows Hangar `exited-with-subordinates` with that ssh's pid in `relatedCoalitionPIDs`; it goes once that ssh ends (to be moved out of the app's coalition with #17). "Stop Running in Background" ends no session, here or on the machine. Record whether "App Running in Background" appears. |
| X-154 | With three session tabs: `kill -9` the app (by the pid the conventions' pattern finds), then launch; `kill -SEGV` it and dismiss the dialog, then launch; and run it from Xcode and press the stop button, then launch. | The sessions survive each, with the same pids, and every tab reattaches, as in X-101 and X-102. |
| X-155 | With two session tabs, note the daemon's pid and when it started (`launchctl print gui/$UID/<the label> \| grep "pid ="`, `ps -o lstart= -p <pid>`). `kill -9` it and time how long the new one takes (`until pgrep -f "Hangar daemon" >/dev/null; do sleep 0.2; done`). Then `kill -TERM` the new one, once a few seconds after it started and once after more than ten. Each time press ⌘T right after the kill. | launchd starts the daemon again each time, with a new pid, but no sooner than ten seconds after it last started it, however it ended: one that ran for three seconds is back after about seven, one that ran for nine after about one, one that ran for ten or more at once. The two sessions are untouched, with parent 1 from then on. A tab that is opened while no daemon runs is not started by the app at once: the log has "The daemon could not be asked for a session" and "The daemon was found gone, and is waited for", and the tab waits for the new daemon, however long its hold is: its session is the new daemon's child, as every later one, and nothing else is done, also when the system was asked to start the daemon earlier in the life of the app. Only when no daemon came within ten seconds of the kill and five more is the system asked to start it (`kickstart`, once in the life of the app), then the agent registered anew (once in the life of the app), and then the session started by the app itself; the log says which. So for a daemon that is gone for good the first new tab waits about 25 seconds (ten of the hold and five, five after the kickstart, five after the registration anew) before the app starts its session, and the sign comes; every later tab is started by the app at once. No sign shows in the sidebar for a daemon that is only on its way back. |
| X-156 | Two session tabs. System Settings ▸ General ▸ Login Items & Extensions: turn Hangar off under Background App Activity. Come back to Hangar, press ⌘T, and run `/tmp/netprobe <host> 22 both` in an old tab. Click the warning at the bottom of the sidebar, and its button. Quit, launch. Turn the switch on, come back to Hangar, press ⌘T. | With the switch off, `H agent status` says "requires approval", the daemon is gone and both sessions run on, with parent 1; the probe says "connected". When the window comes back, a yellow sign is at the bottom of the sidebar; its popover says "Background activity is off for Hangar. Sessions started now end when Hangar quits. Turn Hangar on under System Settings ▸ General ▸ Login Items & Extensions.", and "Open Login Items Settings…" opens that pane. The new tab works, and the log has "A session was started by the app itself". After the quit that one session ends within seconds, and the two old ones are there at the launch: record it if they are not. With the switch on, the sign goes when the window comes back, and the next tab's session is the daemon's child. |
| X-157 | `H agent unregister`. Turn Hangar off under Background App Activity, if the row is there. Do a fresh launch with the setting, and click the sign at the bottom of the sidebar. Then turn the switch on, come back to Hangar's window, and press ⌘T. | Tabs get sessions, started by the app itself. The system refuses the registration: the log has "The agent could not be registered: the system did not permit it, as it does not while the person has Hangar's background activity turned off:" with the system's words, "Operation not permitted" and "SMAppServiceErrorDomain 1" (on a system that refuses with the named code instead: "The agent is registered, and the person has turned Hangar's background activity off:" with its words). The sidebar's sign says "Background activity is off for Hangar. …" with the button "Open Login Items Settings…", not the system's raw error. `H agent status` does not say "enabled", and no daemon runs: nothing is turned on behind the person's back. With the switch on again, the sign goes as soon as the window comes back, before any new tab; the next new tab registers the agent, and its session is the daemon's child. |
| X-158 | An update. One build of Hangar on the Mac ("One copy" above), Local Network allowed. In a session tab: `while :; do /tmp/netprobe <host> 22 both >> /tmp/x158-old.log; sleep 5; done`. Quit. Build the same branch again with other code into another folder (a changed text is enough), and compare `dwarfdump --uuid` of `Contents/MacOS/Hangar` in both apps. Move the first app aside, delete it, move the other build in at the same path, and `lsregister -u` the folder it was built in. Launch, press ⌘T, run the same loop there into `/tmp/x158-new.log`, and both probes once in a tab on the old view. Read both logs after a minute, then remove them. | `dwarfdump --uuid` prints the same UUID for the two programs, and different ones for the two `Contents/Frameworks/HangarKit.framework/HangarKit`, where the code is. The old tab reattaches to a session whose program is gone from the disk. The log has "The daemon is another build, or runs a program at another path, and is asked to start again", at the launch already, the old daemon's "was asked to start again, and exits", and a new "The daemon listens on …" with another pid and another build. The new tab's session runs the new file. **Every line of both logs says "connected", before and after the update,** and the tab on the old view connects too: macOS asks nothing, and `log show --predicate 'process == "nehelper"'` has no "does not match cached UUIDs" for Hangar. The app's log lines from before and after the update read as sentences, none cut or mixed up. Before the program's UUID was pinned, every line of the old tab's log after the update said "No route to host". |
| X-159 | With a build of `main` from before #79 (`dd36f36`): two session tabs, quit. Launch this build on the same layout, close one of the two tabs, and press ⌘T. | Both tabs reattach, to `hangar-session serve …` processes with parent 1. Closing one ends its session. The new tab's session is `…/Hangar session serve …` under the daemon. |
| X-160 | With a session tab open, `kill -STOP` the daemon, and press ⌘T. Wait for its prompt, and press ⌘T again. | The first new tab has a session after about ten seconds, started by the app itself once the daemon did not answer: the log has "The daemon could not be asked for a session" and "A session was started by the app itself". No sign shows in the sidebar. The second finds no answer, waits five seconds, and has the system start the daemon again ("The daemon does not answer, and the system is asked to start it again"): its session is the new daemon's child. No tab is left without a session. |
| X-161 | With the daemon and sessions running and the app quit: `open <the app>`, then `lsappinfo list \| grep -c '"Hangar"'`. | The app opens (no error -600), there is one Hangar among the apps and one Dock icon: neither the daemon nor a session is an application to the system. |
| X-162 | In a session tab that was reattached after a quit: `osascript -e 'tell application "Finder" to get name of startup disk'`, then `echo hello \| pbcopy; pbpaste`, then `open .`. | One question, "“Hangar” wants access to control “Finder”", with Hangar's text, and none the second time; the disk's name, `hello`, and a Finder window. |
| X-163 | `env \| sort > /tmp/env-session.txt; ulimit -a` in a session tab, and the same into `/tmp/env-old.txt` in a tab on the old view. `diff` the two. | The same, but for what is about the terminal (`TERM_SESSION_ID` and the like) and the shell's own. In particular `PATH`, `HOME`, `LANG`, `SHELL`, `SSH_AUTH_SOCK` and `TMPDIR` are the same, and so are the limits: the shell's environment comes from the app, not from the daemon. |
| X-164 | With two sessions running: `H agent unregister`, then `H agent status`, then ⌘T twice. | "not registered" both times, the daemon gone within about five seconds, and the two sessions running on. The agent is registered again by a new tab, and `H agent status` says "enabled" after the second at the latest. The first new tab registers it and is the daemon's child, whether or not Hangar's window came to the front between the unregistration and ⌘T: an app that still took the daemon for ready finds it gone and looks once more for that tab. |
| X-165 | Twenty session tabs with ⌘T. End all sessions (the conventions' line), launch, and read the log. | Every tab gets a session, with no more than four asked of the daemon at once. Record the time from the first to the last "was started, process N", and the memory of one session process (`ps -o rss= -p <pid>`): a session is now the whole app's program. Before #79 a start took about 150 ms. |
| X-166 | On a real Mac, with SIP on: from a reattached session tab after a quit, `ls ~/Desktop`, the microphone (X-124) and the camera. Then log out and in. | Each question names Hangar, with Hangar's text, once. Record what a logout does to the daemon and the sessions. Cannot be run on the VM: with SIP off it enforces none of them. |
| X-167 | A moved app. With the agent registered and a session tab open, quit. Move the built app to another folder on the same volume (`mv`, not a copy), launch it from there, and press ⌘T. Then `H agent status` with the new path, `printf '{"ask":"hello"}\n' \| nc -U "${TMPDIR}hangar-debug/daemon"`, and the `ps` line. Move the app back afterwards, launch, press ⌘T, and clean up. | The old tab reattaches. `H agent status` says "enabled" from the new path too, and the daemon that runs still names the old path. At the launch the log has "The daemon is another build, or runs a program at another path, and is asked to start again", the old daemon exits, and launchd starts it from where the app is now: `hello` then names the new path. The new tab's session is that daemon's child and runs the program at the new path; no tab shows "could not be started". If the daemon does not come back from the new place, the first new tab has "this copy's agent is registered anew" in the log, and works. Moving back goes the same way. Before the fix the daemon was taken for this build, started sessions from the old path, and every new tab failed. |
| X-168 | A daemon that is only just starting. With a session tab open, `kill -9` the daemon and press ⌘T within two seconds. Read the log. | The tab has its session within the daemon's hold (X-155) plus a moment, as the daemon's child, however long the hold was: the log has "The daemon was found gone, and is waited for", and no "the system is asked to start it again" for it. A daemon that is on its way is waited for and not ended. |
| X-169 | Looking changes nothing. `H agent unregister`, quit, launch with the setting and tabs that reattach, and click in and out of Hangar's window a few times without opening a tab. Then the same with the agent registered and the daemon stopped by `kill -STOP`. | `H agent status` stays "not registered", and no daemon runs, until a new tab is opened. With the daemon stopped, the log has no "registered anew" and no "asked to start it again" until a new tab is opened: coming to the window registers nothing and starts nothing. |

To run again, because they pass through what changed: X-81 to X-83, X-86, X-87, X-93,
X-100 to X-123, X-114 for a window without the setting, the K-cases on quitting, and
V-19 to V-21 for tabs on another machine, whose sessions are started as before.

### hangar-session on Linux

The session program on a Linux machine (#101): built on a Mac, copied to the machine by
hand, and run there through ssh as Hangar will run it (#16). No app is in these cases.
A window is played by a script that speaks the protocol through
`ssh -T <machine> hangar-session connect <session>`:
`HangarRelay/Tools/window.py <machine> <session>`, written `window.py` here.
Its commands are `resize`, `start <program>`, `start` alone for the shell the session
chooses, `type <text>`, `attach`, `detach`, `terminate`, `close`, `go` to leave without
a word, and `wait <seconds>`.

Before you start:

- `<machine>` is the Linux machine as ssh names it. The program is on its `PATH` as
  `docs/hangar-session-on-linux.md` says: `ssh <machine> hangar-session` prints the
  usage and ends with 64.
- `$S` is the session's process id, which `start` prints. "The journal" is
  `journalctl -t hangar-session --since -5min` on the machine.
- The sessions' folder is `/tmp/hangar-<uid>/`, written `/tmp/hangar-1000/` here.
- End each case with no session left: `pgrep -f "hangar-session serve"` prints
  nothing, and the folder is empty.

| ID    | Steps                                                                                  | Expected                                                                                   |
|-------|----------------------------------------------------------------------------------------|--------------------------------------------------------------------------------------------|
| X-126 | On a Mac: `HangarRelay/build.sh all --tests`.                                 | For each CPU a static ELF program and the tests (`file` says so), the three sizes, and at the end SwiftTerm's revision, which is the one in Xcode's `Package.resolved`. |
| X-127 | `ssh <machine> hangar-session start a1`. Then on the machine: `ls -la /tmp/hangar-1000`, `ps -o pid,ppid,sid,tty,cmd -p $S`, `ls -l /proc/$S/fd`. | A pid and status 0, back within a second: ssh is not held. The folder is `drwx------`, `a1` a socket `srw-------`. The session's parent is 1, its session id its own pid, and it has no terminal. Its descriptors are `/dev/null` three times, a socket, the folder, and what the runtime has of its own (`eventpoll`, `eventfd`, `timerfd`, `signalfd`, the journal's socket): nothing of ssh's. |
| X-128 | `window.py <machine> a1`, then `resize`, `start /bin/bash`, `type echo hi; tty\r`. On the machine: `ls -l /proc/<the shell's pid>/fd`. | Both `hello`s, the session's with the emulator the Mac's sessions name (`SwiftTerm+6d86d9f71f35:` at this pin). `processes` with the shell's pid. The output, with `hi` and a `/dev/pts/N`. bash holds the pty on 0, 1 and 2 and its own 255, and nothing else. |
| X-129 | `go` in that window, or kill its ssh.                                                  | The session and bash run on. The journal has "The connection to the window ended" and "No window is connected: the shell runs on". |
| X-130 | `window.py <machine> a1` again, then `resize`, `attach`, `type echo $$\r`.            | `processes` names the same shell. A paint comes, with what the first window left on the screen, and then `painted`. The same bash answers with its pid. |
| X-131 | A second `window.py <machine> a1` while the first is connected.                        | The first reads `CLOSE` with `"reason":"replaced"`, and its `connect` ends with 0. The journal has "Another window connected: the one before is told so", and no error. |
| X-132 | `rm /tmp/hangar-1000/a1; kill -USR1 $S`. Then `rm` again with no window connected, and wait. | The socket is back within a second. The second time it is back by itself within 40 seconds. The journal has "The socket was gone and is made again" twice. |
| X-133 | With a window connected: `kill -TERM $S`.                                              | The window reads `CLOSE` with `"reason":"terminated"`. No session, no bash and no socket is left. The journal has "Signal 15 arrived: the session ends, and its shell with it". |
| X-134 | A new session with bash in it. `kill -9 $S`. Then `hangar-session connect a1 < /dev/null; echo $?`, and `hangar-session start a1`. | The socket's file stays. bash is gone, by the hangup of its closed pty. `connect` says "no session listens on /tmp/hangar-1000/a1" and ends with 69. `start` prints a new pid and listens there. |
| X-135 | `hangar-session start a1` five times while a session listens there.                    | Each ends with 73 and "a session listens there already". The first session is untouched: the same pid, and nothing about a connection in its journal. |
| X-136 | In a session's bash type `claude`, and wait for its screen. `go`. `window.py` again, `attach`. Quit Claude Code. | The paint shows Claude Code's screen as it is by then, and `painted` has its `program_status`. Typing reaches it. Record which `program_status` messages came. |
| X-137 | A session with bash in it. Close every connection to the machine (`ssh -O exit <machine>` for a shared one), wait a minute, and connect again: `ps -p $S`, `ls /tmp/hangar-1000`, `loginctl list-sessions`, `loginctl show-user $USER`. Then `window.py`, `attach`, type. | Record: whether the session and its shell ran on, whether the socket is there, what logind says of the login the session was started from, `Linger`, and whether `/run/user/<uid>` is still the same folder (leave a file in it before). `docs/hangar-session-on-linux.md` says what this showed. |
| X-138 | `ssh -t <machine> hangar-session connect a1`. Then rename the program on the machine and `ssh <machine> hangar-session connect a1 < /dev/null; echo $?`. Rename it back. | With a terminal: the usage, and 64. Renamed away: "command not found", and 127. |
| X-139 | A session with bash in it whose folder is inside one of yours: `HANGAR_SESSION_FOLDER=/tmp/hx/in hangar-session start a1` after `mkdir -m 700 /tmp/hx`. Beside it a socket in a folder nobody locks: `mkdir /tmp/hx/control`, and in it a socket that something listens on. Put `e /tmp/hx - - - 1s` into `~/.config/user-tmpfiles.d/x139.conf`, wait three seconds, `systemd-tmpfiles --user --clean`. Then `kill -9 $S`, wait, and clean again. Remove the line and the folders. | The session's socket stays, held by the session's lock on its folder, while the control's socket and folder go. With the session killed, its stale socket goes too. The cleaner has to meet the session's folder as a subfolder, as the system's own does under `/tmp`: a line that names the session's folder itself empties it, lock or not. |
| X-140 | Twenty sessions with bash in each. `ps -o rss= -p <the pids>`, and `Pss` from `/proc/<pid>/smaps_rollup`. | Record the resident memory of one, and what of it is its own. |
| X-141 | On the machine, with a session listening: `timeout 5 hangar-session connect a1 < /dev/null; echo $?`. The same on a Mac with `<the app>/Contents/MacOS/Hangar session connect` and a socket's path. | 0, at once, on both: `connect` sees that its input has ended. 124 is the timeout, and means that it stayed. Whether the session's `hello` came through, and whether the session took the connection for a window, is a matter of a moment. |
| X-142 | On the machine: `kill -STOP $S`, then hold nine connections to the session's socket open (a few lines of Python with `socket.connect`), and with them open `hangar-session connect a1 < /dev/null; echo $?` and `hangar-session start a1; echo $?`. Then `kill -CONT $S` and end the session. | `connect` says "the session on /tmp/hangar-1000/a1 does not answer" and ends with 75, at once: it does not wait with the others. `start` says "a session listens there already" and ends with 73. |
| X-143 | A session with bash in it. `ssh <machine> hangar-session end a1; echo $?`, then `pgrep -f "hangar-session serve"` and `ls /tmp/hangar-1000/` on the machine. Then the same `end` again. | The session's pid on a line, and 0. Within a second no session, no bash and no socket is left. The journal has "Signal 15 arrived: the session ends, and its shell with it". The second `end` says "no session listens on /tmp/hangar-1000/a1" and ends with 69. |
| X-144 | `hangar-session start a1` twice. Then on the machine: `mkdir -m 000 /tmp/hx144`, `HANGAR_SESSION_FOLDER=/tmp/hx144 hangar-session connect a1 < /dev/null; echo $?`, and the same with `end`. Remove the folder and end the session. | The second `start` ends with 73 and "a session listens there already", and the first session is untouched: the same pid. `connect` and `end` into the folder that may not be entered say "connect failed: Permission denied" and end with 71, not 69: nothing says that no session is there. |
| X-145 | `ssh <machine> hangar-session start a1`, then `window.py <machine> a1` with `resize`, `start` (no program), `type echo $0 $SHELL $TERM $PWD; env \| grep -c ^SSH_; echo "[$LIBDISPATCH_LOG]"; echo $PATH\r`. | The session's `hello` lists `host-shell-1` among its features. The shell answers `-bash /bin/bash xterm-256color /home/claude` (your shell and home), `0`, and `[]`. Record `$PATH`: it is your login shell's, not the short one of a command through ssh. The journal has "The window named no shell: /bin/bash is started as -bash, in /home/claude", and nothing of the environment. |
| X-146 | `ssh <machine> 'SHELL=/nonexistent hangar-session start a2'`, then `window.py <machine> a2` with `resize`, `start`, `type echo $0 $SHELL\r`. End both sessions. | The shell of your account in `/etc/passwd` runs, as a login shell, and `SHELL` names it: a `SHELL` that cannot be run is not started. |

## Remote machines

The machines a person lists in `remotes.json` (`docs/remote-machines.md`). V-1 to V-15
read the log, which says everything that was read and left out. What the window shows of
the machines is under "Remote workspaces" below. Run the scratch scheme: the file is
`/tmp/hangar-scratch/remotes.json`. "The log" is what this prints:

```bash
log show --last 2m --predicate 'subsystem == "com.secfolder.Hangar" AND category == "Remotes"'
```

"Launch" means: quit the app, write the file, and launch without removing the folder
(`open -n --env HANGAR_HOME=/tmp/hangar-scratch <the app>`). In every case the window
opens as always, with its workspace and a local shell. A machine that is listed and in
use makes the sidebar show headers, and Hangar connects to it only once a workspace is
made on it: none of these cases makes one. Use destinations that are not real machines,
or machines you may connect to.

| ID   | Steps                                                                                  | Expected                                                                                   |
|------|----------------------------------------------------------------------------------------|--------------------------------------------------------------------------------------------|
| V-1  | Write the example of `docs/remote-machines.md` into the file. Launch.                  | Two lines, in the file's order: `Remote machine "Playground": playground` and `Remote machine "Build box": ci@build.example.com, switched off`. |
| V-2  | Put a line `// mine` inside the list. Launch.                                          | No machine. One error: "remotes.json could not be read: The given data was not valid JSON.", with the line and the column of the `/`. |
| V-3  | Make the top of the file the list itself: `[ { "name": …, "destination": … } ]`. Launch. | No machine. One error: "remotes.json could not be read", which says that an array was found where a dictionary was expected. |
| V-4  | Two machines, the first with the destination `-oProxyCommand=touch /tmp/owned`. Launch. | The second machine's line, and `Ignored in remotes.json: the machine "…", whose destination starts with "-" and would be an option to ssh`. |
| V-5  | Two machines named `Playground`, with different destinations. Launch.                  | One machine line, with the first destination, and `Ignored in remotes.json: a second machine named "Playground"`. |
| V-6  | `"version": 1` at the top, and three machines: one with `"enable": false`, one without a `name`, one with the destination `host -p 22`. Launch. | The first machine's line, without "switched off". Four "Ignored" lines: the field "version" at the top of the file, the field "enable" of machine 1, machine 2, which has no name, and the third machine, whose destination has a blank in it. |
| V-7  | An empty file. Launch. Then remove the file and launch.                                | No line in the category, either time.                                                      |
| V-8  | Launch with one machine. Then add a second one to the file, give the first `"enabled": false`, and press ⇧⌘,. | Two new lines, in the file's order, the first with ", switched off": the file is read again with the config. |
| V-9  | Then take the comma between two fields out of the file, and press ⇧⌘,.                 | One error, with the line and the column. The machines read before stay known: their headers stay in the sidebar, and the warning sign at its bottom shows the error (V-31). |
| V-10 | A comma after the last machine of the list. Launch.                                    | The machines are read as without it: Foundation takes that comma, though JSON has none there. |
| V-11 | Two machines with the destinations `"-\u0301oProxyCommand=x"` and `"-\u200doProxyCommand=x"`, written with those escapes, and a third that is fine. Launch. | The third machine's line, and for each of the two "whose destination starts with "-" and would be an option to ssh": a dash with a mark on it, or joined to what follows, is still a dash. |
| V-12 | Four machines named `"Play\u2028ground"`, `"Play\nground"`, `"\u2060"` and `"Home \ud83d\udc68\u200d\ud83d\udc69\u200d\ud83d\udc67"`. Launch. | One machine line, for "Home" with its family emoji. Machines 1 and 2 are ignored, each "which has a line break or a control character in its name", and machine 3, "which has an empty name". |
| V-13 | A machine with the field `"en\nable\u001b[31m": false` and a second field whose name is longer than 40 characters (a field Hangar does not know, not the machine's `name`: a machine's own name may be that long). Launch. | The machine's line. Two "Ignored" lines on one line each: the first name with `\u{A}` and `\u{1B}` where the line break and the escape were, the long one cut after 40 characters with "…". |
| V-14 | Make the file a link to a file that is not there (`ln -s /tmp/hangar-scratch/gone.json /tmp/hangar-scratch/remotes.json`). Launch. Then the same after a launch with one machine, and press ⇧⌘,. Then a file with `chmod 000`, and a folder at the path. | Each time one error, "remotes.json could not be opened:", with "It is a link to a file that is not there.", "… Permission denied." and "… Is a directory.": a link that leads nowhere is not "no file". |
| V-15 | A file of nothing but a UTF-8 byte order mark (`printf '\xEF\xBB\xBF\n'`). Launch. Then the mark with a list of one machine behind it. | No line the first time. The machine's line the second time.                                 |

### Remote workspaces

Workspaces on a machine from `remotes.json` (#16): every tab is a session on that
machine, reached through the system's `ssh`. These cases need a Linux machine you may
connect to, with `hangar-session` on the `PATH` a command through ssh sees
(`docs/hangar-session-on-linux.md`), and a key that `ssh` uses without asking.

Before you start:

- The scratch scheme, and in `/tmp/hangar-scratch/remotes.json` one machine named
  `Playground` whose destination is that machine as `ssh` names it, written `playground`
  here. Where a case says "⇧⌘,", that is Reload Configuration.
- "On the machine" means a shell there, through your own `ssh playground`, not Hangar's.
  The sessions' sockets are in `/tmp/hangar-<uid>/`, written `/tmp/hangar-1000/` here,
  named `hangar-debug-<UUID>` for a debug build. `ls /tmp/hangar-1000/` counts them, and
  `pgrep -f "hangar-session serve"` their processes.
- On the Mac, the shared connection's socket is in
  `"$(getconf DARWIN_USER_TEMP_DIR)hangar-ssh/"`, written `<path>` here for the one file
  in it. `ssh -S <path> -O check playground` says whether a master runs, and
  `pgrep -fl "hangar-ssh"` lists it (`[mux]`) and one `ssh` for each connected tab.
- "The log" for these cases is the category `Remote`:
  `log show --last 5m --predicate 'subsystem == "com.secfolder.Hangar" AND category == "Remote"'`.
  What working on another machine brings is a notice there, and in the category
  `Terminal`: a connection that was lost or ended (`ssh` ending with 255), a machine that
  was not reached, a session that is gone (69) or says nothing. An error is what somebody
  has to mend: a `hangar-session` there that is missing, too old or does not run, a
  status nobody expects, and what cannot be read. A tab that "could not be started"
  stays an error whatever the reason, as on this Mac.
- Afterwards: quit Hangar, end every session on the machine
  (`for s in $(ls /tmp/hangar-1000/); do hangar-session end $s; done`), and end the
  master (`ssh -S <path> -O exit playground`). Nothing of a case is left then.
- Claude Code on the machine, where a case uses it, is only started and quit. It is
  never logged in and runs nothing.

| ID   | Steps                                                                                  | Expected                                                                                   |
|------|----------------------------------------------------------------------------------------|--------------------------------------------------------------------------------------------|
| V-16 | No `remotes.json`. Launch.                                                             | The sidebar and the "+" look as they did before machines: no header, no arrow beside the "+", no File ▸ New Workspace On, no Reconnect Tab in the Window menu, no warning sign. |
| V-17 | List Playground and a second machine with `"enabled": false`. Launch. Click the "+" at the bottom of the sidebar, then File ▸ New Workspace On. Then, with `window-show-toolbar = true`, open the menu of the "+" in the toolbar (the arrow, or a long press). | Two headers, "This Mac" and "Playground", in the sidebar's own style for a header and without an icon, the second with no workspace under it. No third header. The click adds a workspace under This Mac, and that "+" has no arrow and no menu, as before machines. File ▸ New Workspace On and the toolbar's menu list Playground only. |
| V-18 | Right-click the Playground header ▸ New Workspace. In its tab: `hostname`, then `echo $0 $TERM $TERM_PROGRAM`. Look on the machine and on the Mac. | A prompt within about three seconds, under the Playground header. The machine's host name, and `-bash xterm-256color Hangar` (your login shell there). One socket `hangar-debug-<UUID>` on the machine. One socket in `hangar-ssh/` on the Mac. |
| V-19 | Open two more tabs in that workspace (⌘T). `ssh -S <path> -O check playground`, `pgrep -fl hangar-ssh`, and on the machine `pgrep -fc "sshd.*@notty"` or `ss -tn` for the connections. | "Master running". One `[mux]` process and three `ssh … connect`. One sshd connection on the machine, and three sockets. Each new tab starts in the home folder there, whatever folder the selected tab is in (known, #18). |
| V-20 | In a remote tab: type, `seq 1 200000`, resize the window and `stty size`, `top`, and a program that reads the mouse. `time seq 1 200000` there and in a tab on this Mac. | Everything works as in a tab on this Mac. Record how long `seq` takes in each. |
| V-21 | `sleep 600` in one tab, and `echo $$` in each, noted. Quit (⌘Q) and launch again, keeping the layout. Look at `layout.json`. | Quitting asks nothing. At launch the tab area says "Connecting to Playground…" for a moment, then every tab is as it was: the same screen, the same `$$`, `sleep` still running. `layout.json` has `"version" : 2`, `"machine" : "Playground"` on the workspace and on each session, and no destination. |
| V-22 | Quit. On the machine: `hangar-session end <one name>`. Launch.                         | That tab has a new shell (another `$$`, an empty screen) and the others are as they were. The number of sockets on the machine is the number of tabs. |
| V-23 | Quit. End every session on the machine. Launch.                                        | Every tab has a new session, under the same header. Nothing is started on this Mac for them: `hostname` says the machine in each. |
| V-24 | Add a machine `Nowhere` with the destination `192.0.2.1`, ⇧⌘,. Header ▸ New Workspace on it. Meanwhile type in a tab on this Mac. Then Window ▸ Reconnect Tab. | Within ten seconds (at once where the system says "Network is unreachable", and at ssh's ten-second limit where nothing answers) the tab says that its session could not be started, that the machine was not reached, with `ssh`'s own line (a timeout, or "Network is unreachable"), and names Log In… and Reconnect Tab. The tab on this Mac stays usable all along. Reconnect Tab tries again and says the same. No session and no socket anywhere. |
| V-25 | With a saved Playground workspace of two tabs: quit, point `playground` in `~/.ssh/config` at an address that does not answer, launch. Look on the machine (through the right address). Then put the address back and choose header ▸ Reconnect. | Each tab says that its session could not be reached, with `ssh`'s line, and that it still runs if it did. No new socket appears on the machine: nothing was started in its place. After Reconnect both tabs are back with their screens and their shells. |
| V-26 | With three remote tabs, `sleep 600` in one: `ssh -S <path> -O exit playground`. Then Reconnect Tab in one, header ▸ Reconnect for the others. Then end the master again, and close one lost tab. | Each tab says that the connection to its machine was lost and that its session keeps running. Reconnect brings each back with its screen, `sleep` still running. The lost tab that is closed is gone from the machine too: one socket fewer, a moment later. |
| V-27 | On the machine, rename `hangar-session` away. A new tab in the Playground workspace. Then put the #101 build in its place (`hangar-session.101`) and Reconnect Tab. Then the real one, and Reconnect Tab. | Renamed away: the tab says that `hangar-session` was not found on the machine and where to read what to do. With the old build: that the program there is older than this Hangar needs. No shell is left behind by either (`pgrep` on the machine, after half a minute). With the real one, Reconnect Tab gives a prompt. |
| V-28 | `sleep 600` in a remote tab. Set `"enabled": false` on Playground, ⇧⌘,. Look on the Mac and on the machine. Then `true`, ⇧⌘,. | The header and its workspaces go, and a workspace on This Mac is selected (one is made when there was none). No `ssh … connect` is left and the master is gone. On the machine the session and `sleep` still run. Switched on again, the workspace is back, its tabs say "Connecting to Playground…" and then show what they showed. |
| V-29 | Rename the machine in the file to `Sandbox`, ⇧⌘,. Quit and launch. Then rename it back, ⇧⌘,. | The workspace stays under a header "Playground" with a warning sign, whose tooltip says that Playground is not in remotes.json. Its tab area says "Playground is not in remotes.json. Its sessions may still run there." A second, empty header "Sandbox" is there. Quit and launch keep all of that. Renamed back, the tabs connect to the same sessions. |
| V-30 | With a connected Playground workspace: change the destination to the machine's `user@address`, ⇧⌘,. `ls` the `hangar-ssh/` folder before and after. | The tabs say "Connecting to Playground…" and come back with their screens. The socket in `hangar-ssh/` has another name, and the old one is gone. |
| V-31 | With a saved Playground workspace: quit, put `// mine` into `remotes.json`, launch. Click the warning sign. Then mend the file, ⇧⌘,. | Both headers, the Playground one with its warning, and the tabs parked as in V-29. A warning sign at the bottom of the sidebar: its popover has "remotes.json could not be read", with the line and the column. Mended, the warning goes and the tabs connect. |
| V-32 | A second machine named `Playground`, and one with the destination `-oProxyCommand=x`. Launch. Click the warning sign. Make a workspace on Playground. | The popover lists both under "Ignored in remotes.json:". Playground works, with the first destination. |
| V-33 | (macOS 27) Two workspaces under This Mac and two under Playground. Drag one within each group. Then drag a Playground workspace into This Mac, and a local one into Playground. | Within a group the workspace moves. Across groups nothing changes when it is dropped. Record what shows during such a drag. On macOS 26.6 nothing can be dragged, as before. |
| V-34 | (macOS 27) Drag a tab of a workspace on This Mac onto a Playground workspace. Then a tab between two Playground workspaces. Then T-39, T-58 and T-59 with the headers showing. | Onto another machine: no highlight, and nothing moves. Between two workspaces of one machine: the row lights up, the tab moves, and its shell runs on (`echo $$` before and after). T-39, T-58 and T-59 pass inside a group. |
| V-35 | On the machine, `claude` in a remote tab (not logged in: its first screen). Then quit it with Ctrl-C twice. Quit Hangar and launch. | Its screen shows, the tab gets its dot and the workspace the Claude logo. Quit, both go. The log (category `ClaudeCode`) shows no question about that tab, `layout.json` has no `claude` for it, and after the relaunch nothing is typed into the tab. |
| V-36 | A remote tab at its prompt: ⌘W. Then `sleep 600` in one, ⌘W, Cancel, ⌘W, Close. Then `sleep 600` in another and ⌘Q. | At the prompt the tab closes without a question, and its socket is gone from the machine. With `sleep` in front, the question says that closing will end "a program on the remote machine". Cancel keeps the tab, Close ends the session there. ⌘Q asks nothing about remote tabs, and `sleep` runs on. |
| V-37 | Twelve tabs in Playground workspaces. On the machine, count the sshd connections.      | All twelve get shells. Ten ride the shared connection, and the others have connections of their own. Record the number, and what the log says. With an account that needs a password (logged in through Log In…), the eleventh tab says that the machine was not reached, Reconnect Tab on it says so again, and the ten go on working: nothing ends their connection. |
| V-38 | Quit, end the master, and `ssh-keygen -R <the machine's host>` on the Mac. Launch and open a remote tab. Then header ▸ Log In…, answer `yes`, and header ▸ Reconnect. | The tab says that the machine was not reached, with "Host key verification failed.", and names Log In…. Log In… opens a workspace on This Mac with the `ssh -S … -o ControlMaster=auto …` line entered, where `ssh` asks about the key. After `yes`, Reconnect gives the tab its prompt, and asks nothing. |
| V-39 | In a remote tab: `PS1='$ '`, `printf '\033]0;\007'`, `cd /tmp`. With `tab-numbering` off (the default) and on, and `workspace-title` each way. Then quit and look at `layout.json`. | The tab and the workspace are called "Playground" where a tab on this Mac would show a folder (the tab shows its position with `tab-numbering` on), never `~` or a path of this Mac. `layout.json` has no `directory` for the tab. |
| V-40 | Without `experimental-relay`: tabs on this Mac, their shells counted with `pgrep`, a quit and a launch. With it: quit and launch, X-100. Then W-1 to W-5 and T-1 to T-5 with and without headers. | Tabs on this Mac are as before in both settings: without the setting no `hangar-session` runs for them and a launch gives them new shells, and with it they find their sessions again. The W and T cases pass with headers showing and without. |
| V-41 | With a connected Playground workspace: `ssh -S <path> -O exit playground` (what `ssh` does by itself after ten minutes without use), and Reconnect the tabs that say their connection was lost. Then end the master again while no tab is being opened, and open a new tab (⌘T). `ls` the `hangar-ssh/` folder and `ssh -S <path> -O check playground`. | The new tab gets its prompt as any other: Hangar asks whether the connection is still there, finds it gone and makes it again. One socket in `hangar-ssh/`, "Master running". The log (category `Remote`) has no error for that tab. |
| V-42 | In `~/.ssh/config` on the Mac, under the machine's host: `SessionType none`, `StdinNull yes` and `ForkAfterAuthentication yes` (what a block for a tunnel has). Quit, end the master, launch with a saved Playground workspace, and open a new tab. Take the three lines out again. | Every tab finds its session and the new one gets a prompt, as without the lines: Hangar's own commands undo them. No tab says that its session is gone, and no new socket appears on the machine in place of an old one. |
| V-43 | With two connected Playground tabs, make the shared connection one whose network is gone and that `ssh` still keeps: on the machine, `kill -STOP` the `sshd` process of that connection (`pgrep -u $USER -f "sshd.*@notty"`). Open a new tab (⌘T). When it has said that the machine was not reached, choose Reconnect Tab, wait for its answer, and choose it again. Then `kill -CONT` or `kill` the stopped `sshd`. | The new tab says after about twenty seconds that its session could not be started. The first Reconnect Tab says the same after about thirty seconds, and ends the dead connection: `ssh -S <path> -O check playground` then says that no master runs, and the two older tabs say that their connection was lost. The second Reconnect Tab gives a prompt over a connection made anew, and Reconnect brings the older tabs back with their screens. The log (category `Remote`) has no error for any of it but "could not be started". |
| V-44 | Two workspaces under This Mac and one under Playground, a This Mac one selected. Move the pointer over the Playground header and click the arrow that shows there. Click it again. Then collapse This Mac, and right-click its header. Quit and launch. Look at `layout.json`. | The arrow shows only while the pointer is over the header. The Playground workspace goes out of sight and comes back, and after each click what is typed goes to the terminal: the keyboard does not stay in the sidebar. This Mac collapses around the selected workspace: its terminal stays, and no row is highlighted. The collapsed header still offers New Workspace. After the launch This Mac is collapsed as it was left, with the same workspace selected, and `layout.json` has `"isThisMacCollapsed" : true`. Collapsing Playground instead gives `"collapsedMachines" : [ "Playground" ]`. |
| V-45 | With Playground collapsed and a This Mac workspace selected: Playground header ▸ New Workspace. Collapse Playground again, select the last workspace under This Mac, and choose Select Next Workspace. Collapse it again, and close every workspace under This Mac. | Each time the Playground group expands by itself, with the workspace in it selected: the selection never moves to a row that is out of sight. |
| V-46 | Move the pointer over the This Mac header, then the Playground header, and click the "+" that shows on each. Collapse Playground and click its "+" again. Then look at the header of a machine that is not in `remotes.json` (V-29). | A "+" in a circle shows beside the arrow only while the pointer is over the group. Each click adds a workspace in that group and selects it, the Playground one as a session on the machine (`hostname`), and what is typed next goes to its terminal. On the collapsed group the click expands it. The machine that is not listed has the arrow and no "+". |

## Scratch folder

With the environment variable `HANGAR_HOME` set to a folder, the app reads `config`,
`themes/` and `remotes.json` from that folder and keeps `layout.json` in it, and leaves
your own files alone. The "Hangar (scratch)" scheme sets it to `/tmp/hangar-scratch`; the "Hangar"
scheme does not set it.

Before H-1, quit the app, remove `/tmp/hangar-scratch` if it is there, and note what
these print:

```bash
stat -f "%Sm  %N" "$HOME/Library/Application Support/Hangar/layout.json" "$HOME/.config/hangar/config"
```

| ID  | Steps                                                                                   | Expected                                                                                   |
|-----|-----------------------------------------------------------------------------------------|--------------------------------------------------------------------------------------------|
| H-1 | Choose the "Hangar (scratch)" scheme and run.                                           | One workspace with one tab, in the default font and colors, whatever your own layout and config are. The sidebar shows it as `~`, after its tab's folder: it reads "Workspace 1" only without a tab. |
| H-2 | Open two more tabs and a second workspace, rename the workspace, quit with ⌘Q.          | `/tmp/hangar-scratch/layout.json` exists and holds them.                                   |
| H-3 | Run the `stat` line again.                                                              | Both dates are the ones noted before: nothing of yours was written.                        |
| H-4 | Run the scratch scheme again.                                                           | The workspaces and tabs of H-2 are back.                                                   |
| H-5 | Write `font-size = 20` into `/tmp/hangar-scratch/config`, press ⇧⌘,.                    | Every terminal takes size 20: the config is read from the scratch folder.                  |
| H-6 | Look at the log of that launch (Console, subsystem `com.secfolder.Hangar`, category `App`). | One line says that `HANGAR_HOME` is set and names `/tmp/hangar-scratch`.               |
| H-7 | Quit. Choose the "Hangar" scheme and run.                                               | Your own workspaces, tabs, font and colors are back, as you left them. The log has no `HANGAR_HOME` line. |

## Unit tests

| ID  | Steps                          | Expected    |
|-----|--------------------------------|-------------|
| U-1 | Run all tests (⌘U in Xcode).   | All green.  |

Running the tests launches the real app as their host, so one real shell starts for a
moment. It ends with the test run. That launch keeps its layout in memory: it does not
bring back your workspaces and does not change `layout.json`.

The tests also start `hangar-session`, which is built beside the app, a few dozen times,
for a moment each, and speak the protocol to it. Since #79 they start the app's own
program too, as a session (`Hangar session …`) and as a daemon on a socket of their own
(`Hangar daemon --socket …`), which starts sessions in turn. A session outlives whoever
started it, so those tests keep their sockets in a folder of their own,
`$TMPDIR/hangar-tests/`, and end what they started. Some have a session run `/bin/pwd`
or `/bin/cat` where a shell would be. Afterwards `pgrep -lf "session serve"` and
`pgrep -lf "Hangar daemon --socket"` find none of the tests', and
`ls -A "${TMPDIR}hangar-tests/"` prints nothing. The app that hosts the tests starts no
session of its own, whatever your config says, registers no launch agent, asks the
system nothing about one, and raises no question about the local network: `Hangar agent
status` says the same before and after a run.

The session side's tests also run on Linux, as one static program built with the tool.

| ID  | Steps                                                        | Expected    |
|-----|--------------------------------------------------------------|-------------|
| U-2 | On a Mac: `HangarRelay/build.sh x86_64 --tests`. Copy `HangarRelay/.build/linux/x86_64/hangar-session` and `hangar-session-tests` into one folder on a Linux machine (`scp`). There, in that folder: `HANGAR_SESSION_TOOL=$PWD/hangar-session ./hangar-session-tests --testing-library swift-testing; echo $?`. Then `pgrep -f "hangar-session serve"` and `ls -A /tmp/hangar-tests-$(id -u)/`. | The last line of the run is "Test run with … tests in … suites passed", and the status 0. Afterwards no `hangar-session serve` runs there, and the tests' folder is empty. |

Run U-2 before a change under `HangarRelay/` or `HangarSession/` is merged: Xcode builds
none of it for Linux.

## Known gaps

Not failures of these cases, but behaviour that is missing on purpose for now:

- A window that is closed without being asked, by code that calls `close` on it, cannot
  be kept. "Quit Hangar?" then comes as an alert of its own, after the window is gone.
  Every way of closing that asks first (the red button, ⇧⌘W, ⌘W, a script or another
  app pressing the button or sending "close") gets the question before the window closes.
- With `workspace-title = directory`, a workspace's name follows a `cd` a moment after
  Return is pressed in its first tab, when Hangar asks the shell where it is. A directory
  that changes without Return, inside a program for example, is not noticed until then.
- Sessions do not survive quitting the app in tabs on the old view, which is every tab
  without `experimental-relay = true`. The workspaces and tabs come back, each tab with
  a new shell in the directory of its last one; running programs and scrollback do not.
  A Claude Code session is the exception: it is resumed, as a new process.
- With the setting, a tab's session outlives the app, and since #79 a Force Quit too,
  but not a restart of the Mac: the tabs then come back with new sessions, as on the
  old view. What a logout does was not tested (X-166).
- A session from a build before #79 is not moved under the daemon: it runs on as it
  was started, and ends with a Force Quit and the Background App Activity switch as
  before, until its tab is closed.
- With Hangar turned off under Background App Activity, the sessions that run stay, and
  nothing in Hangar ends them. That was seen on a VM with SIP off (X-110, X-156): on a
  real Mac macOS may end them. A session that is started while the switch is off is the
  app's, and ends when Hangar quits.
- `killall Hangar` and `pkill -x Hangar` end the daemon and every session: all of them
  are processes named Hangar. A second name for the session's process is not possible
  without losing what the name is for: macOS grants Local Network by the program's file.
- Whose name a question about the Desktop, Documents and Downloads folders, the
  microphone or the camera carries when a program in a session raises it was not seen:
  the VM, with SIP off, enforces none of them. Apple Events and the local network were
  seen (X-150, X-162). X-166 is for a real Mac.
- On a Mac with several builds of Hangar under one bundle identifier that are older than
  the pinned UUID, macOS can go by another build than the one under test, and refuse its
  sessions or ask about the local network a second time with its own text. Builds from
  `07049fc` on all have the same UUID for an identifier, and do not do that to each
  other. Since the program is a stub with the code in `HangarKit.framework`, the code has
  a UUID of its own in every build, which log lines, crash reports and `lldb` go by
  (`docs/server-research.md`, section 12.10).
- SwiftUI previews were not seen to work since the program got an entry point of its
  own: on the QA VM Xcode has no Apple account and cannot build the scheme for the
  canvas. The views are now in the framework `HangarKit`, which has no entry point: to be
  checked in Xcode on a real Mac (#107).
- An archive, its signing with the Developer ID throughout and notarization were not
  tried with the program as a stub and the code in `HangarKit` (#108): a release build
  signed by hand, framework by framework, ran with the hardened runtime.
- A release build here is built for code coverage (`ENABLE_CODE_COVERAGE`), and its
  program writes `default.profraw` into the folder it runs in when it exits, or says
  that it could not (#106).
- Any process of the same user can ask the daemon for a session, and so run a program
  with Hangar's permissions. The daemon's socket is the person's alone and the peer's
  user is checked; its code signature is not.
- While sessions run without the app, nothing in the Dock or the menu bar says so, and
  nothing in Hangar lists or ends the sessions that run (#61). A session whose tab is in
  no layout any more runs until its shell ends. The agent is never unregistered by the
  app: `Hangar agent unregister` does that.
- "Quit Hangar?" does not name what runs in a tab on the relay, which quitting leaves
  running, and its text still says that quitting ends what is running (#61).
- A tab that is closed within a few milliseconds of opening can leave its session,
  which has no shell yet, for up to half a minute: a connection that is closed before
  the session took it is never seen by the session, which then ends when the time for
  a first window has run out.
- Stopping the app from Xcode is X-154. Xcode's debugger is attached to the app and not
  to the daemon or a session: attach to those by pid, or run `Hangar daemon --socket
  <path>` by hand.
- Whether a session has a conversation is read from Claude Code's own files: a transcript
  named after the session id, in a folder under `projects` in its config folder. Without
  that `projects` folder Hangar cannot tell, enters `claude --resume` anyway, and Claude
  Code may answer "No conversation found with session ID".
- Resuming enters `claude --resume` and the id, with `CLAUDE_CONFIG_DIR` in front when
  Claude Code was started with one, and nothing else. Flags given by hand, such as
  `--add-dir`, are not repeated. An alias or a shell function named `claude` applies,
  since the shell reads the command. Setting the variable in front of the command is
  tried in zsh and bash, not in fish.
- The config folder is the one Claude Code was started with. The system does not give
  the environment of every process, so if it cannot be read Hangar takes the folder to be
  `~/.claude`.
- A session is asked for about a second and a half after Claude Code reported a new
  activity, or that it is idle, and once more when the answer changed nothing. Quitting
  sooner brings back the session known before that, or none. A session that changed
  without either report is found at the next one.
- A session is found only for Claude Code's own executable running as the program in the
  terminal's foreground: a file named `claude`, or one right inside a `claude/versions`
  folder. Claude Code installed with npm, which runs under `node`, one started by a
  wrapper script, and one on another machine over `ssh` are not asked for their session,
  and their tabs come back as plain shells.
- Resuming applies to Claude Code only. `tab-restore-claude-code-session = false` turns
  it off (G-34).
- The command that resumes a session is entered once the shell has printed something and
  then nothing for 0.4 seconds, or after five seconds. A shell that pauses longer while it
  starts gets the command before its prompt, and may show it twice.
- The command is not entered when a key was pressed in the tab before that moment, or
  when a program the shell started has the terminal. The tab keeps its session, and the
  next launch tries again. A question the shell's own startup asks, such as an update
  prompt, cannot be told from a prompt, and gets the command as its answer.
- A change to the config takes effect when it is read again: with ⇧⌘,, at the next launch,
  or when the system switches between light and dark. The file is not watched.
- A `keybind` line moves a command to new keys; the command's old keys stop working.
  Key sequences, `global:` and the other prefixes, and key tables are not read.
- A `keybind` line on a character key, such as `ctrl+k`, follows the keyboard layout that
  is active when the key is pressed.
- A tab's directory is checked shortly after Return is pressed in it. A directory that
  changes in another way, for example through a key bound in the shell, is picked up at
  the next Return or the next change to the layout.
- A tab remembers the directory of its own shell. A shell started inside it, a program
  that moves around such as `claude`, and a remote shell under `ssh` do not change it.
- A layout written by a newer version of the app, or one that cannot be opened, is left
  alone: the app starts with "Workspace 1" and saves nothing for that launch, without a
  message on screen.
- A layout that cannot be read is set aside without a message on screen. The reason is
  in the log (Console, subsystem `com.secfolder.Hangar`).
- A tab has a dot, and asks for attention, only for a program that reports its status
  to the terminal (OSC 7501), as Claude Code 2.1.295 and newer does. The terminal bell and
  the notifications a program sends (OSC 9, OSC 777) do nothing yet.
- Claude Code reports no status inside `tmux`, so a tab running it there has no dot.
- A tab that asks for attention posts no system notification and puts no badge on the
  Dock icon. With Hangar out of view, the sound is the only sign.
- There is no handy way to make Claude Code fail on purpose, so the red dot and its
  sound are tried with a status typed by hand (A-38), not with Claude Code itself.
- A task that Claude Code started and that waits for an answer, while Claude Code itself
  goes on, should mark the tab as needing input. This is covered by unit tests only.
- The app's two attention sounds are borrowed from herdr and are to be replaced (#50).
- A program that was killed keeps its dot until Return is pressed at the shell prompt
  of its tab (A-8, A-9).
- The blue, green and red dots differ in color only. The gray ring and the orange dot's
  halo can be told apart by shape, and VoiceOver reads every dot in words.
- The sidebar icon names Claude Code only. Another program that reports its status gets
  the dots, on a tab and on the terminal icon, but no icon of its own.
- The Claude logo is Anthropic's mark and is in the app for now: its guidelines have not
  been read yet (`Hangar/ClaudeCode/claude-logo-NOTICE.txt`).
- A shell that cannot be started, because the system is out of processes or of ptys,
  cannot be made to happen by hand. A tab on the relay then stays open and reads "The
  shell could not be started:" with the system's reason. This is covered by unit tests only.
- With `experimental-relay`, a program that asks whether the terminal shows images and
  then for its device attributes gets the two answers in the wrong order, and takes it
  that images do not work. The headless terminal answers the second at once, and the
  window's terminal the first a moment later.
- A tab that is detached has no window to act in. What a program does there to the
  window is lost: a copy to the clipboard with OSC 52, the bell, a notification. Its
  output, its title and what it reports about itself are not: the headless terminal
  keeps them.
- A Reattach carries over what SwiftTerm lets be read of a terminal, and loses the rest
  (`docs/server-research.md`, section 12.3). Lost are: images and links a program drew,
  the marks of shell integration, a character set a program switched to and its tab
  stops, the place the view was scrolled to, its selection and its find bar. Of the
  screen behind a full-screen program, the margins and the pen its cursor was saved with
  are lost too, and so are the kitty keyboard flags of the screen that is not shown and
  the ones a program pushed below the ones in force. A sequence the shell is in the
  middle of printing at that moment, such as an image, is cut short.
- A tab on the relay whose session process is gone cannot be brought back: it stays open
  with the line that says so until it is closed, and a new tab is a new shell (X-86).
  Reattach gives such a tab a view only when it has none, and that view shows the line
  alone. With the setting on, a tab never runs without its session process (X-88).
- A session process ends with the app: quitting, a crash and an update of the app all
  end every shell, as before. Outliving the app is #57.
- A shell that ignores the hangup lives up to ten seconds after its tab closed or the
  app went, and its `hangar-session` with it. Then it is killed, or, when the session
  process was killed itself, left with its pty closed.
- A tab on another machine is not reconnected by itself: after the network went, the
  Mac slept or the machine restarted, the tab says so and waits for Reconnect Tab, or
  Reconnect on its machine's header (#17). While a connection is dead and `ssh` has not
  noticed, a tab looks frozen: there are no keepalives yet.
- A new tab on another machine starts in the home folder there, not in the selected
  tab's folder, and no folder is saved for it (#18).
- The close question for a tab on another machine does not name the program, and a job
  in the background there is not seen (#19, #60).
- A tab that is closed while its machine is not reached, and a workspace that is closed
  while its machine is not in `remotes.json`, leave their sessions on the machine. They
  are ended there by hand (`docs/remote-machines.md`), and nothing lists them (#19).
- Claude Code in a tab on another machine shows its dot and its logo, and its session is
  not tracked, saved or resumed (#20).
- Past ten tabs on one machine, each further tab makes an ssh connection of its own,
  which fails where a password is needed (#17).
- Passwords, passphrases and host keys are asked in a terminal, through Log In…, not in
  a sheet. Hangar installs and updates nothing on a machine (#62).
- `end`, and a second Hangar that connects, take a session's window from the one that
  has it: that tab says its session is now shown in another Hangar (#17).
- A program cannot choose the pointer with OSC 22, as it can in Ghostty. The pointer is an
  arrow while the program reads the mouse and the I-beam otherwise.
- Trackpad scrolling matches Ghostty on a Retina display. On a display that is not
  Retina, Ghostty scrolls twice as far for the same movement.

## Results

| Run date | Section | Passed | Failed IDs | Notes |
|----------|---------|--------|------------|-------|
| 2026-11-25 | Scratch folder (H-1 to H-7) | 7 of 7 | none | Run by `hangar-tester`; file checks done by hand. Quit through the menu, not ⌘Q. H-7 was look-only. |
| 2026-11-26 | Mouse in programs that read it | — | none | Checked by the user in daily use: scrolling in `claude` and the pointer work. Cases not run one by one. |
| 2026-11-26 | M-1 (wheel down), M-3 (without Shift), M-4 | 3 of 3 | none | Run by Claude through computer use, scratch scheme. The pointer was read in the debugger, since screenshots do not show it. |
| 2026-11-25 | T-22, T-23, Z-1, Z-2, Z-4, Z-5, Z-6, Z-9, B-6, R-16 | 10 of 10 | none | Run by Claude through computer use, scratch scheme, while fixing #33 to #37. Z-9 with three cycles. Numbering (P-10, P-13, W-6, W-10) covered by unit tests, not run on screen. |
| 2026-11-26 | Launch (L-1 to L-4) | 4 of 4 | none | Run by Claude through computer use, scratch scheme (#2). L-4 with the user's config and themes copied into the scratch folder. |
| 2026-11-26 | Sessions (S-1 to S-14) | 14 of 14 | none | Same run. S-9 with the red button and S-10 through the Hangar menu (the key tool treats ⌘Q as a system combo): 14 shells before, none left after. Finding: closing the last workspace with ⌥⌘W leaves its shell running until the next tab or workspace is created. Closing it from the context menu did not. |
| 2026-11-26 | Workspaces (W-1 to W-10) | 9 of 10 | W-9 (text out of date) | Same run. W-9: the File menu has no "New Window", but ⌘N adds a workspace, as B-5 and T-15 say. W-1 and W-8 name a toolbar button that exists only with `window-show-toolbar = true`; the first run used the "+" in the sidebar and ⌘B, and both also passed as written with that setting on. W-5 and the shell leak above: see Sessions. W-7 run on macOS 27.2.1. |
| 2026-11-26 | Tabs (T-1 to T-15) | 15 of 15 | none | Same run. T-14 in light and dark mode. T-12 run on macOS 27.2.1. Also T-16 (light and dark; the pointer press on the "+" was not checked), T-17 to T-23 passed. T-20 run with edits to the scratch config. |
| 2026-11-26 | Config and appearance (C-1 to C-5) | 5 of 5 | none | Same run. The system appearance was switched by hand for C-1 and C-2, and with AppleScript (System Events) for C-4, then set back to dark. C-1 and C-2: four tabs, three of them off screen, all took the dark theme and the new font size 22 on the appearance change alone, with no reload. C-3 passed. C-4: launched with the real font, then the scratch config got an uninstalled font and the system went from dark to light; all three tabs, two of them off screen, fell back to a monospaced font with no reload. C-5: left Option+B moved the cursor back a word. Right Option+B typed `∫` and did not move it. The right key was sent by a short CoreGraphics script that set the right Option device bit (`NX_DEVICERALTKEYMASK`), since the key tool, `cliclick` and System Events send only a generic Option, which the app treats as the left key. |
| 2026-11-26 | Unit tests (U-1) | 1 of 1 | none | 643 of 643 tests passed. |
| 2026-11-26 | G-2, G-3, G-6, G-7, G-12, G-13, G-15, G-16, G-19, G-20, G-22 to G-26, G-28, G-29, B-12, N-1, N-4, E-15, H-6 | 22 of 22 | none | Run by Claude through computer use, scratch scheme, with edits to `/tmp/hangar-scratch/config` and ⇧⌘, (the user allowed config and theme changes). The config was put back afterwards. G-23 and G-15 checked in the log. With a forced single light theme under a dark system appearance the tab strip's labels are white on white, nearly unreadable. |
| 2026-11-26 | P-2, P-7, B-1 to B-6, B-10, B-19, K-14, R-1 to R-3, R-7, R-9, R-10, G-14, G-30 | 19 of 19 | none | Run by Claude through computer use in the same pass, as they fell on the way. B-10 and B-19 by reading the File, View and Window menus only. |
| 2026-11-27 | Claude Code and attention (A-1 to A-50, A-52), G-34, W-11 | 53 of 53 | none | Run by Claude through computer use, scratch scheme, with real Claude Code 2.1.330 (Haiku, default mode and `--permission-mode default`). Sounds were not heard: each playback was read from the app's unified log (an `AudioQueueNewOutput` per play, told apart by format and length: Funk 2.3 s, Hero 1.2 s, Submarine 1.6 s, Basso 0.9 s, the app's mp3s 44.1 kHz for "needs input" and 48 kHz for "finished"). A-40: the icon stayed blue past the point where the first task should have ended, but the check sat close to that point. A-14 and A-32 were also run with sound. |
| 2026-11-27 | A-51 | 1 of 1 | none | First run, Claude Code 2.1.330: `claude --model sonnet` with a prompt, then quit and launch. Hangar entered only `claude --allow-dangerously-skip-permissions --resume <id>` (the alias adds the first flag), as designed, but Claude Code came back on its default model (Haiku 5.5), although the transcript recorded `claude-sonnet-5-5`. Not an empty session, and not Hangar. Second run, Claude Code 2.1.332 (it updated itself during the day): the user's own session, resumed by Hangar, came back on Sonnet 5.5, and so did the session from the first run, resumed by hand. Claude Code 2.1.330 did not keep the model on resume, 2.1.332 does. |
| 2026-11-27 | A-50, A-39 | 2 of 2 | none | A-39 was run after the user switched Reduce Motion on in System Settings: eight frames of the tab's dot and five of the workspace icon's dot, taken half a second apart while Claude worked, were all the same steady blue; both went back to a gray ring when it finished. Whether the dot pulses with the setting off was not compared in the same run. A-50 was run after the user signed in to `~/.claude-test` themselves: `layout.json` held the session `id` and `configFolder`, and after quit and launch the resumed process had `CLAUDE_CONFIG_DIR=~/.claude-test` in its environment and the conversation back. `~/.claude-test` was left in place. A-8, A-9 and A-36 (killed Claude Code) were run in a second pass, after the user ran the `kill -9` command; all three passed. After the kill, the shell received mouse-report sequences as typed text (`35;48;23M…`): the killed program left mouse reporting on. |
| 2026-11-27 | Z-4, Z-6 | 2 of 2 | none | Run by Claude through computer use, scratch scheme, while fixing #55. Z-6 with one tab and with two, by a short title and by a title of 84 letters without a space, pressed at its start, middle and end. Also with `macos-titlebar-style = native`, with `window-show-toolbar = true` and with `window-show-tab-bar = never`; the config was put back afterwards. Before the fix the same drag by the title text left the window in place whenever the tab strip showed. A drag is a press, several pointer moves and a release sent together: the tool's one-step drag moves no window, even by an empty part of the title bar. |
| 2026-11-27 | K-6, K-19 (alert text, seen while testing) | — | — | Finding, not a pass or fail. The close and quit alerts name a Claude Code tab by its version, "what is running in it: 2.1.330", not by `claude`. K-6 says the alert names the program; for Claude Code it names the executable's file name inside `claude/versions`. |
| 2026-11-30 | S-15 | 1 of 1 | none | Run by Claude in the VM, scratch scheme, while fixing #63. The environment was read from the tab's shell with `ps eww`: 56 variables, `SHELL=/bin/zsh`, `TERM_PROGRAM=Hangar`, `TERM_PROGRAM_VERSION=0.2`, the app's `PATH`, `TMPDIR` and `SSH_AUTH_SOCK`. S-16 was not run. |
| 2026-11-30 | K-2, K-3, K-15, K-16, K-19, K-20, K-24 to K-27 | 10 of 10 | none | Run by Claude through computer use in the VM, scratch scheme, while doing #27. K-24 with Return for a tab and for quit. K-25 with ⌘W, ⌥⌘W and ⇧⌘W; the alert kept its target. K-26: Return and a click on "Cancel" answered the alert. Escape sent by the computer-use tool did not reach it, while Escape sent through System Events did; that is the tool, not the app. K-27 was not a real logout, which would have ended the test session: a script sent the app the quit Apple event with the reason `kAEReallyLogOut`, and the app quit with `sleep` running and no question; the same event without a reason asked "Quit Hangar?". |
| 2026-11-30 | K-14, K-28, K-29, K-30 | 4 of 4 | none | Run by Claude in the VM, scratch scheme, while fixing #65. K-28 through System Events. K-29 from `lldb`, twice: before and after K-30. K-30 driven through accessibility (⌘T, ⌘N, a resize, minimise, full screen), then looked at in a screenshot. Finding: `tell application "Hangar" to close window 1` does not reach the window at all, before or after this change; it ends in "AppleEvent timed out", and the window stays without a question. No window-manager tool (Raycast, Rectangle) is installed in the VM, and the Dock offers no "Close" for a window here. |
| 2026-11-30 | T-24, T-25, T-28, K-31 | 4 of 4 | none | Run by Claude through computer use in the VM, scratch scheme, while doing #66. T-28 read from the menu bar through accessibility. T-26, T-27, T-29 and K-32 were not run on screen: a context menu showed in one screenshot of three, so the greyed-out items of T-27 could not be seen; the rule behind them is the one T-28 showed in the File menu, and it has unit tests. |
| 2026-11-30 | S-6, T-9, W-12 to W-15 | 6 of 6 | none | Run by Claude in the VM, scratch scheme, while doing #54. Keys were sent through System Events, and what was open was read from `layout.json` after each step. W-12 with ⌘W and with `exit`; the "×" and the context menu were not clicked, they send the same request as ⌘W. W-15 answered with Return. |
| 2026-11-30 | P-17, P-18, P-19 | 3 of 3 | none | Run by Claude in the VM, scratch scheme, while doing #29. A script watched the file's modification time every 20 ms. P-17 with five ⌘T and with four ⌘1 to ⌘4: one write each. P-18 with a change every half second for eight seconds: two writes, 5.8 s after the first change and 1 s after the last. P-19: one write at the quit, with the new tab. How long one save takes with 20 tabs open was not measured. |
| 2026-11-30 | W-16, W-17, W-19, W-20, W-21, W-23 | 6 of 6 | none | Run by Claude through computer use in the VM, scratch scheme, while doing #43. W-17 with the terminal title only, in a second workspace. W-20 with `cd /tmp/hangar-demo/build`: "build". W-21 read from the window's title through accessibility. W-23 with Claude Code 2.1.332 in a tab that was not the first, with the title read from the title bar five times a second for 45 seconds: three titles (the directory, "Claude Code", "Haiku about hangars"), so the default stays `tab`. W-18 and W-22 were not run on screen; both have unit tests. |
| 2026-11-30 | T-12, T-14, T-30 to T-34 | 7 of 7 | none | Run by Claude through computer use in the VM (macOS 27.2), scratch scheme, while doing #30. T-30 with 14 and with 30 tabs in a window 1100 points wide. T-31 with the wheel sideways. T-32 with ⌘1, ⌘5, ⌘8, ⌘9 and ⇧⌘]. T-12 and the drag of T-34 with five tabs: tab 2 dropped behind tab 3, read back from `layout.json`; the same drag was made on the strip before the change, with the same result. A drag of the selected tab over several places did not move it in either version when made by the tool. T-35 was not run. |
| 2026-11-30 | T-36, T-37 | 2 of 2 | none | Run by Claude through computer use in the VM, scratch scheme, while fixing #46. T-36 with three tabs in `/private/tmp/hangar-demo/build`: before the fix, in a window 984 points wide, tab 1 showed ⌘1 and tabs 2 and 3 showed nothing; after it none of the three shows a hint at that width, and all three do at 1024 points. The cause was the font: "⌘1" is 17.8 points wide and "⌘2" to "⌘9" are 19.2 to 20.2. T-37 with 14 tabs in a window of 984 points, the widest this screen has: tabs 1 to 8 showed their hints. |
| 2026-11-30 | W-24 to W-29 | 6 of 6 | none | Run by Claude through computer use in the VM, scratch scheme, while doing #51. W-29 with an orange hammer: `layout.json` held `"icon" : "hammer"` and `"color" : "orange"`, and the row had both after a relaunch. W-30 was not run on screen; which icon a workspace shows while Claude Code runs has unit tests. |
| 2026-11-30 | Finding text (F-1 to F-8, F-10) | 9 of 9 | none | Run by Claude through computer use in the VM, scratch scheme, while doing #52. F-3 with Return, ⇧Return, ⌘G and ⇧⌘G, and with `line 7`: 11 of 11, then 1 of 11 at the top of the scrollback, then 11 and 10. F-6 with "Done" and ⇧⌘F; Esc was not pressed, because the tool's Escape did not reach the app in an earlier run. F-10 read from the menu bar through accessibility. F-9, F-11 and F-12 were not run on screen. |
| 2026-11-30 | Ghostty settings and themes (Y-1 to Y-5, Y-7) | 6 of 6 | none | Run by Claude through computer use in the VM, scratch scheme, while doing #48, with Ghostty 1.4.0 installed and a config written by hand. Y-2: font size 18, the padding and `My Light` showed at once. Y-3 with the system switched by AppleScript and back. Y-5: the app was also stopped once with the question still open; the next launch did not ask either. Y-7 with the template Ghostty had written in Application Support: it was no reason to ask, and is left out of a copy. Y-6, Y-8 and Y-9 were not run on screen; they have unit tests. |
| 2026-11-30 | Importing Claude Code sessions (I-1 to I-4) | 4 of 4 | none | Run by Claude through computer use in the VM, scratch scheme, while doing #64, with Claude Code 2.1.332 started in Ghostty 1.4.0 in `/tmp/hangar-demo/build` and given one prompt. The sheet listed that session ("build-cb", idle) and the session that ran the test itself ("hangar-28", busy), which was left unticked. I-2: the workspace took Claude Code's title as its name, and the earlier answer was on screen again. I-3: only "hangar-28" was listed. Ghostty and Hangar had to be started with a clean environment: started from a Claude Code session they inherit its variables, and Claude Code then runs as a child session that is not listed. I-5 to I-8 were not run on screen; they have unit tests. |
| 2026-11-30 | S-17 | not run | — | Could not be run in the VM while fixing #67. With SIP off, macOS refuses to prompt for an app Apple did not sign: its log says "CS_PLATFORM_BINARY set but not AppleSigned; prompt policy is Deny", and a program asking for the microphone in a tab is denied without a prompt, before and after the fix. Checked instead in the built apps: Debug and Release both have the usage text in Info.plist and `com.apple.security.device.audio-input` in their signature, and Release has the hardened runtime. To be run on a real Mac. |
| 2026-12-02 | Relay (experimental): X-1, X-7, X-8, X-42, in part | 4 of 4 | none | Run by Claude in the VM, scratch scheme, while doing #77, as a smoke check and not case by case. X-1: prompt, typing and `ls -G` colours, one shell, the log line. X-7 and X-8 in one question: five answers, each once, with `rgb:ffff/ffff/ffff` for the white background. X-42: without the line, a prompt, typing, one answer to `\e[c` and no log line. Before the cases were written, also seen once: `stty size` followed a resize (22 92, then 18 67), `exit` closed a second tab, and ⌘W on `sleep 300` named `sleep` and "Close" left no shell. Everything else in the section was not run. |
| 2026-12-02 | Relay (experimental), after the review: X-1, X-5, X-7, X-8, X-24, X-42, X-44, X-45, in part | 8 of 8 | none | Run by Claude in the VM, scratch scheme, as a smoke check after the session side was split off (#77), not case by case. With the setting on: prompt, typing, `ls -G` colours, the log line; DA1, the background, the cursor position, the image query and `\e[5\x18n` in one question, five answers, each once; `stty size` after a resize (20 74); `sh -c 'seq 1 3000000; echo LAST'` showed `LAST` after 19 s; the `exec` form closed its tab and left the app running with one shell; ⌘W on `sleep 300` named `sleep`, and "Close" left no shell and no `sleep`. With the setting off: prompt, typing, one answer each to `\e[c` and `\e[5\x18n`, "MT title" on the tab, `exit` closed a second tab, the same `seq` took 7.4 s, and ⌘W on `sleep 300` with "Close" left no shell and no `sleep`. X-43 and X-46 were not run. |
| 2026-12-02 | Relay, Reattach and Detach: X-48, X-49, X-56, X-58, X-64, X-65, X-71, in part | 7 of 7 | none | Run by Claude in the VM, scratch scheme, while doing #78: one short try for each thing only the running app could settle, not case by case, with keys given to the two commands in the config. X-49: after a coloured listing the screen was the same before and after a Reattach, typing went on without a click, `stty size` stayed at 28 92, and the log said the repaint matched (7.5 KB, read in 2 ms; with 528 full lines of scrollback 61 KB, 4 ms). X-56 and X-58: the note showed, a title set during a `sleep` reached the tab, and what was printed meanwhile was there after the Reattach. X-64, first half: a background set with `OSC 11` and a palette entry set with `OSC 4` survived a Reattach, after a fix: the view restyled itself when it landed in the window. X-65: with `metal-renderer = true` the fresh view drew, with its cursor. X-71: `^[[O`, one size report, `^[[I`. X-48: the two items came and went with the setting on ⇧⌘, and were greyed out in a tab opened before it. Everything else in the section was not run. |
| 2026-12-03 | Relay, Reattach and Detach: one try after the reviews | 1 of 1 | none | Run by Claude in the VM, scratch scheme, at `d66e7dd`, to settle one question of the code review. In a tab on the relay, `trap 'echo WINCH' WINCH`, then two Reattaches: nothing was printed, `stty size` stayed at 28 99, and both log lines said the repaint matched. So a fresh view that is laid out at the size it was painted at does not send the shell a window change. The changes made after the reviews (X-73, X-74, and the cases named in that round's report) were not run on screen by the developer. |
| 2026-12-03 | Relay, the session protocol: X-75, X-77, X-78, X-79, with X-1, X-7, X-24 and X-49, in part | 8 of 8 | none | Run by Claude in the VM while doing #58: one short try for each thing only the running app could settle, not case by case. Debug build, scratch folder: a fresh launch and a second tab each wrote "runs behind the relay" and "The session speaks protocol 1, with SwiftTerm+6d86d9f71f35:"; typing, `ls -G` colours, `stty size` and one answer each to `\e[c` and `\e]11;?\a`; two Reattaches matched (7175 bytes in 2 ms, 39 030 bytes in 3 ms); five tabs opened and closed left the shell count at 2, with five "ended" lines; ⌘W on `sleep 300` named `sleep`, and "Close" left no shell and no `sleep`. X-79 in a tab on the relay only, with `sleep 25`: the dot stayed through the `sleep` and two Returns, and went with a Return at the prompt. X-78 in release builds, window of 900 by 450 points: 4.17 s and 4.09 s with the protocol, 4.43 s and 3.97 s at `504e0bb`, `3000000` last in both. During `yes` the main thread spent 2 of 1722 samples in the protocol's client. X-76, the tab without the relay of X-79, memory in X-77, quitting, and everything else in the section were not run. |
| 2026-12-03 | Relay, the session protocol: X-80, first half, after the reviews | 1 of 1 | none | Run by Claude in the VM, debug build, scratch folder, after the relay was made to go on looking at its shell (#58, fix round). Two seconds after `sleep 1; cat` was entered, ⌘W named `cat`, and "Close" left no shell and no `cat`. The same with `sleep 1; sleep 100`: the alert named `sleep`, which by then was the second one, and "Close" left none. The log had the two "speaks protocol 1" lines and two "ended" lines, and no error. The second half of X-80 and everything else were not run on screen by the developer in this round. |
| 2026-12-04 | Relay, sessions that outlive the app: X-81, X-91, X-100 and X-117 in part | 4 of 4 | none | Run by Claude in the VM while doing #57: one short try for each thing only the running app or the built tool could settle, not case by case. Debug build, scratch folder: a fresh launch wrote "runs in a session of its own" and, 150 ms later, "was started, process N"; the session's parent was 1, its `zsh` its child, the socket in `hangar-debug/` under the id in `layout.json`; after a quit the session and its `zsh` were there and its log said "No window is connected: the shell runs on"; the next launch wrote "was found" with the same pid and "The repaint was read (6951 bytes, in 1 ms)", and showed the prompt. Release builds, a window of 900 by 450 points: `seq` to three million took 4.03, 3.98 and 3.98 s over the socket and 4.01 and 4.03 s in `8ad0fe5` over pipes. The release tool with the hardened runtime started a session whose `lsof` had `/dev/null` three times, its socket, the pty and SwiftTerm's pipes. By hand with the built tool and a script as the window: a session outlived its window with `cat` running, the next window was told the same shell pid and was painted, a deleted socket came back at SIGUSR1 and by itself after about 40 s, SIGTERM left nothing, a stale socket was replaced by the next `start`, and `start` on a socket in use gave 69. X-100 to X-124 were not run on screen by the developer. |
| 2026-12-05 | hangar-session on Linux: X-126 to X-140, and U-2 | 16 of 16 | none | Run by Claude while doing #101, from the sandbox through ssh, with `window.py` as the window. Built on the QA VM (macOS 27.2, swift.org 6.4.2, static Linux SDK 0.1.0), run on the playground (Ubuntu 26.04 in LXC, x86_64, two CPUs, 2 GiB, systemd 259). X-126: x86_64 58 772 000 bytes stripped and 22 824 753 gzipped, aarch64 56 818 208 and 22 118 091, both static ELF by `file`, SwiftTerm at `6d86d9f`; aarch64 was not run. X-127: back in about 10 ms. X-130: a paint of 7127 bytes. X-132: back 0.2 s after SIGUSR1, and by itself after 19 s. X-135: five of five. X-136: Claude Code was logged out, so its first screen, the question whether the folder is trusted, stood for it: `program_status` `blocked` for `claude-code` at its start and in the paint (9560 bytes), empty after two Ctrl-C; it was never logged in and ran nothing. X-137: 2 min 20 s with every connection closed, `Linger=no`, `KillUserProcesses` at its default: the session and bash ran on, the socket was there, logind showed the old login as `closing`, `/run/user/1000` still had the file left in it, and a new window was painted and typed into the same bash. X-139: a first try with the line on the session's folder itself emptied it, lock or not, which is why the case names a folder above; as written, the session's socket stayed, the control's socket and folder went, and the killed session's socket went on the next run. X-140: 30.8 to 36.1 MB resident, 32.4 MB in the middle, 20.9 MB as one session's share, and 25 MB more used memory for each session with its bash. U-2: 481 tests in 38 suites passed, ten runs of ten, about eleven seconds each, with no session and no socket left. |
| 2026-12-05 | hangar-session on Linux, after the reviews of #101: X-126, X-128, X-141, X-142, and U-2 | 5 of 5 | none | Run by Claude, as above. X-126 with the script's new checks: x86_64 58 776 096 bytes stripped and 22 825 686 gzipped, aarch64 56 822 304 and 22 119 142; with a Swift setting changed in a copy of `project.xcproj`, and with a revision changed in a copy of the package's `Package.resolved`, the script stopped and said which. X-128 with `window.py` from the repo. X-141: 0 at once on the playground, where the build before stayed until `timeout` ended it (124) after passing the session's 123 bytes of `hello` on; 0 at once on the Mac; through ssh, where the input is a pipe that ends, 0 with the `hello` passed on, and nothing on standard error. X-142: `connect` ended with 75 after a millisecond and said that the session does not answer, `start` with 69; after `kill -CONT` the session logged the nine connections as gone before they were taken. U-2: 483 tests in 38 suites passed, with no session and no socket left. On the Mac, `SessionProcessTests/sessionWithoutAWindowLooksAtItsSocketEverySoOften()`, which had failed once in a full run, passed 200 times of 200 alone, on this branch and on `main`. |
| 2026-12-05 | Remote machines (V-1 to V-10) | 10 of 10 | none | Run by Claude in the VM while doing #15, debug build, scratch folder, with the log read through `log show`; ⇧⌘, was pressed through VNC. V-2: "Unexpected character '/' around line 3, column 5." V-3: "Expected to decode Dictionary<String, Any> but found an array instead." V-9: "Unexpected character '\"' in object around line 3, column 23." Also seen: after a reload with a folder where the file should be, "remotes.json could not be opened: The file “remotes.json” couldn’t be opened." The "Ignored" lines are warnings, which `log show` marks as errors (`E`). After the run no Hangar and no `hangar-session` was left. |
| 2026-12-05 | Remote machines, after the reviews of #15: V-11 to V-15 | 5 of 5 | none | Run by Claude in the VM, debug build of `e933d8e`, scratch folder, as above. V-12: `log show` prints the emoji's joiners as `\040\^M`. V-13: it prints the backslash the app wrote as `\134`, so the line reads `en\134u{A}able\134u{1B}[31m`; the long name came as its first 40 characters and "…". V-14: "It is a link to a file that is not there." at launch and at the reload, "The file “remotes.json” couldn’t be opened because you don’t have permission to view it. Permission denied." and "The file “remotes.json” couldn’t be opened. Is a directory." V-1 to V-10 were not run again on screen; their wording has unit tests. |
| 2026-12-05 | Remote workspaces, while building #16: X-145 in part, V-17 and V-18 in part | 3 of 3 | none | Run by Claude, the developer, one short try each to settle the plan's risks, not case by case: QA runs the cases. X-145 from the sandbox with `window.py`: `hello` listed `host-shell-1`, and the shell said `-bash /bin/bash xterm-256color /home/claude`, `0`, `[]`, with `~/.local/bin` first on `PATH`. V-17 and V-18 in the VM, debug build, scratch folder with Playground, a switched-off machine and a duplicate: the two headers, the "+" with its arrow at the bottom and the warning sign drew; header ▸ New Workspace gave a prompt within about two seconds, `-bash xterm-256color Hangar`, one `hangar-debug-<UUID>` socket on the playground and one master on the VM. Through ssh by hand: five `start`s at once over a fresh master all 0; of twelve commands at once ten rode the master and two made connections of their own ("Session open refused by peer"); `end` of a gone session 69, a missing program 127, the #101 build asked to `end` 64. |
| 2026-12-06 | Background sessions, while building #79: X-147, X-149, X-150, X-156 and X-161 in part | 5 of 5 | none | Run by Claude, the developer, in the VM, one short try each to settle the plan's risks, not case by case: QA runs the cases. Debug build, ad hoc, scratch folder. X-147: status "not registered" then "enabled"; the daemon listened 40 ms after the registration and the first tab had its session 290 ms after it opened; `ps` had `Hangar daemon` under 1 and the session under the daemon; the daemon answered for itself, the session for itself, the shell had the session. No new "App Background Activity" banner was seen for Hangar among the old ones on that screen. X-149: the question came without `NSBonjourServices`, but with the system's text, "This will allow the app to discover, connect to, and collect data from devices on your networks.", and a second one came at the first connection from a session: `nehelper` logged "Received UUID 6D4935AA… for com.secfolder.Hangar.debug does not match cached UUIDs (FE5C5BAB…)" and "allowing creation of a new rule" for the session's path. The VM has three builds under that identifier, none with the cached UUID. Until the second was allowed, `netprobe` in a session got "No route to host". X-150 after that: "connected" in every line while the app ran, through 20 s with the app quit and after the launch and the reattach, the same responsible pid, the session's; `ssh-copy` "Connection refused" plain and with `ConnectTimeout=5`. X-156: switch off gave "requires approval", the daemon logged "was told to end, by signal 15", the session ran on; the yellow sign and its popover with the button came when the window came back; ⌘T logged "A session was started by the app itself"; with the switch on the sign went and the next session was the daemon's. X-161: after a quit `open` worked and `lsappinfo` listed one Hangar. Also measured: a daemon asked to restart was back in 0.12 s when it had run ten seconds, after 10 s when it had not, and after 19 s when `launchctl kickstart -k` was run in that time; `Hangar agent status` took 22 ms. |
| 2026-12-06 | Background sessions, the fix round of #79: X-167 and X-155 in part | 2 of 2 | none | Run by Claude, the developer, in the VM, debug build of `b8bec2f`, scratch folder, one try each. X-167: with the agent enabled and a session running, the app was quit and moved with `mv` to another folder on the same volume. `Hangar agent status` from the new place said "enabled"; the daemon ran on, and its `hello` named the old path with the build of the moved file. At the launch from the new place the log had "is asked to start again", the old daemon exited with 75, and launchd started the daemon from the new place at once (its `hello` named the new path); ⌘T gave a session that was its child and ran the program there. No agent was registered anew. Moving back went the same way. X-155: a daemon that got SIGTERM about four seconds after it started was back after 6.1 s: launchd starts a job again no sooner than ten seconds after it last started it, however it ended. |
| 2026-12-06 | Background sessions, the last round of #79: X-158 by hand | 1 of 1 | none | Run by Claude, the developer, in the VM, debug builds of `07049fc`, scratch folder, one copy of the app registered (seven older ones were unregistered and deleted first, and Hangar.debug's Local Network rule, which had been switched off by mistake, was switched on again in Settings: `DenyMulticast=False`). v1 ad hoc with a probe loop in a session tab; an update to v2, other code, ad hoc, moved in at the same path; then to v3, other code again, signed with the Developer ID. `dwarfdump --uuid`: `6F3C07E9-0F45-578C-99FC-B6007C0EFA30` for all three programs, another for each `Hangar.debug.dylib`. The v1 session's log: 168 lines, none refused, through both updates; the v2 session's: 98, none refused; a v3 tab: connected; a tab on the old view under v2, where the app answers: "connected", and `ssh-copy` "Connection refused". `nehelper` logged "Removing UUIDs" and "Populating the cache with 1 UUID(s) for com.secfolder.Hangar.debug" at each update and no mismatch. At each launch the log had the daemon asked to start again and a new one listening. |
| 2026-12-06 | Background sessions, the final round of #79: X-158, the log and X-155 by hand | 3 of 3 | none | Run by Claude, the developer, in the VM, after the program became a stub with the code in `HangarKit.framework`. The log first: two release builds with the program holding the code, both pinned, differing in one log line: the second's line read `lic}s and status not registered` (the first build's text), and `lldb` took the second build's dSYM for the first build's program; then two release builds as a stub and a framework: the program `554C3C3A-…` in both, `HangarKit` `0DDF88C4-…` and `E81DE296-…`, and each line read right. X-158, debug builds of `c1b6bc0`'s tree, ad hoc, one copy registered, the update another usage text moved in at the same path: programs `6F3C07E9-…` both, `HangarKit` `A1CD6C5C-…` and `8218283D-…`. The old session, whose program was gone: 52 lines, all connected; the new tab's: 32, all connected; a tab on the old view, where the app answers: "connected", `ssh-copy` "Connection refused". `nehelper` repopulated its cache at the update, with no mismatch; the daemon was asked to start again at the launch, and both builds' log lines read right. X-155 with nine seconds of hold left: a daemon that ran a second was killed, and ⌘T 0.4 s later logged "could not be asked" and "was found gone, and is waited for"; launchd started the new daemon ten seconds after the killed one's start, and the tab's session was its child 8.8 s after ⌘T, with no kickstart and no registration anew. |
