<p align="center">
  <img src="assets/icon.png" alt="Zutto's icon" width="96" />
</p>

<h1 align="center">Zutto</h1>

<p align="center">
  <b>The Mac terminal that keeps your Claude Code sessions running.</b><br />
  Quit it, update it, restart your Mac: every session is still there, and you can see which one needs you.
</p>

<p align="center"><sub><i>Zutto</i> (ずっと) is Japanese for "the whole time".</sub></p>

<p align="center">
  <a href="#install">Install</a> ·
  <a href="#quick-start">Quick start</a> ·
  <a href="#other-machines">Other machines</a> ·
  <a href="#notifications-on-your-iphone">iPhone</a> ·
  <a href="#questions">Questions</a>
</p>

<p align="center">
  <a href="#install"><img src="https://img.shields.io/badge/macOS-27%2B-666666?labelColor=333333&logo=apple&logoColor=white" alt="macOS 27 or later" /></a>
  <a href="https://github.com/gritse/zutto/releases/latest"><img src="https://img.shields.io/github/v/release/gritse/zutto?label=release&labelColor=333333&color=666666" alt="latest release" /></a>
  <a href="LICENSE"><img src="https://img.shields.io/badge/license-AGPL--3.0-666666?labelColor=333333" alt="AGPL-3.0 license" /></a>
  <img src="https://img.shields.io/badge/signed%20%26%20notarized-Developer%20ID-666666?labelColor=333333" alt="signed with a Developer ID and notarized" />
  <img src="https://img.shields.io/badge/telemetry-none-666666?labelColor=333333" alt="no telemetry" />
</p>

<!-- needs: assets/demo.gif (or an mp4 dragged into the GitHub editor), 12–15 s, 1200 px wide, under 5 MB.
     Storyboard: (1) eight sessions, blue dots; one turns orange and gets a "1". (2) Click it, answer
     Claude's question, the dot goes blue. (3) ⌘Q: empty desktop for one second. (4) Open Zutto again:
     every tab is there, still working, one has turned green. Put it here, above the screenshot,
     or in its place. -->

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="assets/screenshot-dark.png">
  <img alt="A Zutto window. The sidebar lists workspaces in folders under two machines, This Mac and build-server: most run Claude Code, others lazygit, a dev server and psql, two of them with an icon and colour of their own. A coloured dot on each Claude Code session says whether it is working, waiting for an answer or done. The tab in front is split: Claude Code explains a function on the left, vim shows the file on the right, above a passing test run." src="assets/screenshot-light.png">
</picture>

<p align="center">
  <sub>Each row is a workspace, with its tabs across the top. Its dot: <b>blue</b> working · <b>orange</b> needs you · <b>green</b> done · <b>red</b> failed. The number is how many of its tabs wait for you.</sub>
</p>

## Why

Ten Claude Code sessions in ten tabs of an ordinary terminal:

- one of them stopped to ask you something twenty minutes ago, and you don't know which;
- you quit the terminal, or it updated, and all ten are gone;
- you restart the Mac and spend the morning finding folders and session ids.

Zutto is a terminal made for that way of working: a workspace for each task down the side, its tabs across the top.

<table>
  <tr>
    <td width="33%" valign="top">
      <!-- needs: assets/feature-status.png, the sidebar cropped to 5 rows with one dot of each colour, light and dark -->
      <b>See who needs you</b><br />
      Every session shows what Claude Code is doing: working, waiting for you, done or failed. A sound plays when one needs you. Claude Code reports this itself; Zutto does not guess from the screen. Any other program that reports its status the same way, as Pi does, gets the dots too.
    </td>
    <td width="33%" valign="top">
      <!-- needs: assets/feature-quit.png, the window after a relaunch, or a two-frame "⌘Q, then back" strip -->
      <b>Quit without stopping anything</b><br />
      The window is only a view. A background program, Zutto Agent, holds every tab's shell, so quitting Zutto, updating it or a crash ends nothing. Open it again and each tab is as you left it, full-screen programs included.
    </td>
    <td width="33%" valign="top">
      <!-- needs: assets/feature-resume.png, a tab just after login with `claude --resume …` typed and the conversation back -->
      <b>Restart, and Claude Code comes back</b><br />
      After a restart of your Mac, each tab starts again in its folder at login, and the tabs that ran Claude Code get <code>claude --resume</code> typed for them: the same conversation, no session ids to look up. Programs you list in the settings, such as lazygit, are started again in their tabs too.
    </td>
  </tr>
</table>

## Also

- **Workspaces down the side, tabs across the top.** One workspace for each project or task, with its own name, icon and colour, and as many tabs as it needs. Drag tabs to reorder them or move them to another workspace, and drag workspaces to reorder the sidebar.
- **Tabs named after what runs in them.** Run `lazygit` and the tab is called `lazygit`; back at the prompt it has the folder's name again, and after `cd` the new folder's at once. A name you gave a tab stays, and so does a program's own title. It works in zsh and in bash 4.4 or newer: Zutto has the shell read a small script of its own first. To turn it off, set `shell-integration = none`, or use the Terminal pane of the settings.
- **Your other machines in the same window.** Add another Mac or a Linux machine you reach with `ssh`. It gets its own section in the sidebar, with the same status dots, and its sessions keep running there when you disconnect: every Mac that lists it shows the same tabs, and after it restarts they come back, Claude Code too. [How →](#other-machines)
- **Recent directories.** The arrow beside the + in the toolbar (in a narrow sidebar, hold the + and drag to an entry) starts a workspace in a directory you worked in lately, on this Mac or on another machine, or in one you choose. A directory is listed once you spent ten seconds in it; its whole path shows when the pointer rests on it. File ▸ Recent Directories has the same list, and Clear Menu.
- **Split tabs.** ⌘D and ⇧⌘D split a tab into panes side by side or one above the other, each its own session (with background sessions, as by default). Right-click a pane to move it, take it out to a tab of its own or close it; right-click a tab in the strip to merge it with another or unsplit it. Every Mac that shows the workspace shows the same split. `focus-follows-mouse = true` focuses the pane under the pointer, as in Ghostty.
- **Folders.** Put workspaces in folders, in each machine's section of the sidebar, and in This Mac's with background sessions, as by default: File ▸ New Folder… (⇧⌘N), New Folder… on a section's header, or right-click a workspace ▸ Move to Folder, or drag a workspace onto a folder or to a place in it, and out again. Workspaces and folders share one order: drag either to any place among the others of its section. A click on a folder collapses or expands it; collapsed, it shows its workspaces' most urgent dot and how many tabs wait for you. ⌘N in a workspace of a folder makes the new one in that folder too. The + on a folder, there while the pointer is on it, makes one that starts in the directory most of the folder's workspaces are in; turn that off with `folder-inherit-working-directory = false`, or in the General pane of the settings. Right-click a folder for New Workspace in Folder, Rename…, Move Up and Move Down, and Delete Folder, which keeps its workspaces: they stay where the folder was. Every Mac that shows the machine shows the same folders; which ones are collapsed is each window's own.
- **Bring in what already runs.** File ▸ Import Claude Code Sessions… lists the Claude Code sessions running in your other terminals and resumes the ones you pick in Zutto tabs. Then quit them where they were.
- **Paste or drop images into Claude Code**, also in a tab on another machine: Zutto sends the image there. Drop any other file onto a terminal and its path is pasted, and dragged text is pasted as text.
- **Claude Code's image thumbnails**, in its fullscreen view: a tab shows them as pictures, and they come back with the tab when you open Zutto again or a connection returns. Shift + right-click one ▸ Copy Image puts it on the clipboard, also from another machine. [More →](#questions)
- **Configure it by asking.** Zutto ▸ Configure with Claude Code… opens Claude in Zutto's config folder. Say what you want changed.
- **A settings window that edits your file.** **⌘,** opens it. A change rewrites that setting's line in the config and leaves the rest as you wrote it, comments and all. Keys are recorded by pressing them.
- **Ghostty's config format.** One plain `key = value` file, Ghostty's names for the settings both have, and Ghostty's themes. Zutto offers once to copy your Ghostty settings.
- **Native.** SwiftUI and AppKit, on [SwiftTerm](https://github.com/migueldeicaza/SwiftTerm). No Electron, no web view.

## How it works

Zutto is a terminal and its multiplexer in one app.

```
 Zutto, the window  ──────►  Zutto Agent, in the background  ──────►  one session per tab
 (quit it any time)          (starts at login, keeps your tabs)       (your shell, claude)
        │
        └── your own ssh ──►  Zutto Agent on another Mac,  or  zutto-session on Linux
```

<!-- needs (optional): the same picture as assets/how-it-works.svg in two colour schemes; the text version above is enough to ship. -->

## Install

Zutto needs **macOS 27**.

1. Download `Zutto-<version>.zip` from the [latest release](https://github.com/gritse/zutto/releases/latest).
2. Unzip it and move **Zutto** to Applications.
3. Open it.

Releases are signed with a Developer ID and notarized by Apple. Each one also carries a build attestation, if you want to check where it came from:

```sh
gh attestation verify Zutto-<version>.zip --repo gritse/zutto
```

<!-- needs (optional): a Homebrew cask, then this section starts with `brew install --cask zutto`. -->

## Quick start

1. **Open Zutto and run `claude`.** The first window is a shell in your home folder. macOS says "Background item added" once: that is Zutto Agent, the part that keeps your sessions running.
2. **Open more.** **⌘N** makes a workspace, an entry in the sidebar. **⌘T** adds a tab to it.
3. **Quit.** Then open Zutto again. Everything is where it was.

To change a setting, press **⌘,**, or choose Zutto ▸ Configure with Claude Code… and ask. Every setting is a line in `~/.config/zutto/config`, which Zutto ▸ Edit Config File… opens in your editor. In any Zutto tab:

```sh
zutto config --help          # the format and every setting
zutto config check           # find mistakes, by line
zutto reload                 # apply the file without restarting
```

## Other machines

Add them in Zutto ▸ Settings… ▸ Machines. The dot on a machine's icon says how it stands: green is connected, orange a problem, grey off. Beside a connected machine stands the version of Zutto's agent there, and beside one with a problem a few orange words: click them to see what is wrong and what to do. **ⓘ** opens the details. Drag a machine to give it another place in the sidebar. To switch one off for a while, right-click it there or in the sidebar and choose Disable; Enable in the settings brings it back. Its sessions keep running meanwhile, unless the machine [ends them at logout](#keeping-sessions-after-logout-and-starting-at-boot): then Zutto asks first.

The machines are kept in `~/.config/zutto/remotes.json`, which you can write yourself too:

```json
{
  "machines": [
    { "name": "Studio Mac", "destination": "studio", "kind": "mac" },
    { "name": "build-server", "destination": "me@build.example.com", "kind": "linux" }
  ]
}
```

- `name`: what the sidebar calls its section.
- `destination`: what you would type after `ssh`: a `Host` from `~/.ssh/config`, `user@host`, or a host name or address. Zutto runs your own `ssh`, so your keys, ports and jump hosts apply.
- `kind`: `mac` for a Mac with Zutto, `linux` for a Linux machine.
- `enabled`: `false` switches the machine off. Zutto then does not connect to it, and its group is not in the sidebar.

The settings change only what you change there, and leave the rest of the file as you wrote it. After a change of your own, choose Zutto ▸ Reload Configuration.

What each needs:

- **A Mac**: Zutto installed and opened there once. Its own Zutto Agent holds the sessions, and brings Claude Code back after a restart of that Mac.
- **A Linux machine**: `zutto-session` there, of the same version as the app. See [A Linux machine](#a-linux-machine).

### A Linux machine

On Linux, `zutto-session` is Zutto's agent: the first time a Zutto connects, it starts in the background and keeps the machine's workspaces and tabs. Every Zutto that lists the machine shows the same ones, live, from any Mac. Their sessions keep running when you quit Zutto, when the connection drops, and when you log out there, unless the system ends what a login started (the machine's header then says so: see [below](#keeping-sessions-after-logout-and-starting-at-boot)). After the machine restarts nothing runs until a Zutto connects; then every tab comes back in its folder, the tabs that ran Claude Code get `claude --resume` typed for them, and the tabs that ran a program you listed (Settings… ▸ General ▸ Also bring back, or `tab-restore-programs`) have it started again. That needs `zutto-session` 0.1.9 or newer there. A Linux machine has no config of its own: it follows the list of the Zutto that connected to it last, so a second Mac with another list, an empty one too, replaces the first one's there.

That line is typed as you would type it, so that your own alias or function for `claude` applies: `claude` must be found by your login shell in a new tab, and so must a program you listed. Where `~/.local/bin`, where Claude Code installs itself, is not on that shell's `PATH` (Alpine, for one), add it in `~/.profile`, or your shell's own login file:

```sh
export PATH="$HOME/.local/bin:$PATH"
```

Each release has `zutto-session` for x86_64 and aarch64. On that machine, with the version of your Zutto:

```sh
curl -fsSL https://github.com/gritse/zutto/releases/download/v<version>/zutto-session-<version>-linux-$(uname -m).gz \
  | gunzip > zutto-session
sudo install -m 755 zutto-session /usr/local/bin/
ssh <destination> 'command -v zutto-session'    # from your Mac: Zutto will find it
```

- `/usr/local/bin` works everywhere. Without `sudo`, `mkdir -p ~/.local/bin && install -m 755 zutto-session ~/.local/bin/` works too: Zutto also looks there, which matters where a command run through `ssh` does not have that folder on its `PATH` (Alpine, for one). There `ssh <destination> 'command -v zutto-session'` prints nothing, and Zutto finds it all the same.
- It carries the same build attestation as the app: `gh attestation verify zutto-session --repo gritse/zutto`. To build it yourself, see [below](#building-from-source).
- **To update**, run the same lines with the new version. Always `install` over the program, never `cp`: the agent runs from that file, which `cp` would write into or refuse. Nothing stops: the next time a Zutto connects, the new program takes the sessions over from the old one. To have that at once, right-click the machine's name in the sidebar and choose Reconnect. When the program there is older than your Zutto needs, the machine's header says so, with the release to take. From 0.1.4, which keeps split tabs, and again from 0.1.6, which keeps folders, a Zutto refuses a `zutto-session` older than it needs: the machine's header says it is too old, no workspace of it is shown until you update it, and an alert, once in a run, names every machine that needs the new version and what to do there. Its sessions keep running meanwhile; after the update choose Reconnect on its header.
- **From Zutto 0.1.2 or older**, the first start of the agent ends the sessions older Zuttos left there, once, and each Mac drops their tabs.
- The agent keeps the machine's tabs in `~/.local/share/zutto/`, under the machine's id (`/etc/machine-id`, or else its host name). That matters only where machines share a home folder: each then needs an id of its own, which a machine cloned from another may not have.
- An agent that hangs can be ended with `pkill -9 -f 'zutto-session daemon'`: the sessions run on, the system lets go of what the agent held, and the next connection starts an agent that finds them.
- In a container, or WSL, the same holds: a restart of the container is a restart of the machine.

### Keeping sessions after logout, and starting at boot

This is optional, and yours to set up: Zutto never does it for you.

Some systems end what a login started when you log out: systemd does with `KillUserProcesses=yes` in `/etc/systemd/logind.conf`. The agent was started by Zutto's `ssh` login, so its sessions would end with it, and the machine's header warns of that. Zutto also asks before it switches off, changes or removes such a machine, as its own connection may be the last login there. Running the agent as a systemd user service, kept by lingering, keeps them, and also starts it at boot, so that the tabs and Claude Code are back before any Zutto connects. Put this in `~/.config/systemd/user/zutto-agent.service`:

```ini
[Unit]
Description=Zutto Agent

[Service]
ExecStart=/usr/local/bin/zutto-session daemon
KillMode=process
Restart=on-failure
SuccessExitStatus=143

[Install]
WantedBy=default.target
```

```sh
systemctl --user daemon-reload
systemctl --user enable --now zutto-agent.service
sudo loginctl enable-linger "$USER"
```

The service's agent takes over only once no other agent runs. Where a Zutto has connected already, which is how the header came to warn, the agent that connection started keeps the tabs, and the service's agent ends at once (with 0: no failure); the tabs opened so far belong to that login, and end with it. The simplest is to restart the machine once after setting this up: the service's agent then brings every tab back under itself. Without a restart, end the agent that runs and start the service's, in one go:

```sh
pkill -9 -f 'zutto-session daemon'; systemctl --user restart zutto-agent.service
```

Zutto connects to the new agent by itself, and the warning goes. `systemctl --user is-active zutto-agent.service` then says `active`; if it does not, a Zutto connected first and started an agent of its own: run the line again. Then close and open again each tab that was open before: their sessions still belong to the login, and end with it.

- `KillMode=process`: stopping the service ends the agent alone, not the sessions it started. The next agent finds them.
- `Restart=on-failure` and `SuccessExitStatus=143`: the agent leaves with 0 when a newer one takes over or another already keeps the tabs, and with 143 when it is stopped; neither is a failure to start it again for.
- No `PrivateTmp=`: the agent's and the sessions' sockets are in `/tmp`, where Zutto reaches them.
- Without lingering, systemd stops your user services at your last logout, and the agent with them: worse than no service at all.
- After an update, `systemctl --user restart zutto-agent.service` before a Zutto connects again, so that the new agent runs under the service and not under that login.
- The header's warning is what the agent said when Zutto connected to it: after a change such as lingering turned on, it goes at the next connection, when Zutto is opened again or the agent changes.

Without systemd (Alpine and other OpenRC systems) nothing usually ends at logout, and there is no warning. Where elogind is installed, its `KillUserProcesses=yes` in `/etc/elogind/logind.conf` ends what a login started as systemd's does, and the header does not warn of it: the agent warns only of what it can read, systemd's control groups. An agent started at boot belongs to no login. To start it at boot, as root, with your user's name in place of `me`:

```sh
cat > /etc/local.d/zutto-agent.start <<'END'
#!/bin/sh
su -l me -c 'setsid /usr/local/bin/zutto-session daemon </dev/null >/dev/null 2>&1 &'
END
chmod 755 /etc/local.d/zutto-agent.start
rc-update add local default
```

Or put `@reboot /usr/local/bin/zutto-session daemon` in your crontab, where your `cron` knows `@reboot` (BusyBox's does not).

## Notifications on your iPhone

Zutto's iPhone app tells you when a tab needs you, also while it is closed. In its list choose … ▸ Notifications and turn on **When a Tab Needs You**; two more switches add tabs that failed or finished. Below them each machine says whether it tells your phone, and **Test** has it send a notification.

- **When one comes:** a program has waited for you for ten seconds, and nobody was at a Mac with Zutto open in the last two minutes. While you are there the phone stays quiet, and hears of what still waits about ten seconds after you left.
- **With the app open:** the tab on the iPhone's screen sends nothing. Every other tab tells you as if the app were closed.
- **What you saw** is not told afterwards. On the iPhone that is whatever was on its screen for a second or longer, also a question you left without an answer; the number on the app's icon counts it until it is answered. If you answer at a Mac while the app is closed, the number stays until you open the app or that machine sends its next notification. The next question of that tab is told again. At a Mac it is what finished before you used the Mac: a question you left there is told, as said above.
- **Why one came, or did not:** each machine writes that down, in plain sentences and without names: `~/Library/Application Support/Zutto/Catalog/push.log` on a Mac, `~/.local/share/zutto/catalog/<machine>/push.log` on Linux. It keeps the last few thousand lines. A tab is the first eight characters of its id there; `ps -o args= -p $PPID`, typed in a tab, shows that tab's id at the end.
- **What it says:** the tab, its workspace and its machine, and that it needs you, failed or finished. The number on the app's icon is how many tabs need you.
- **What a machine needs:** Zutto or `zutto-session` 0.1.12 or newer, and a way out to `push.zutto.sh`, port 443. The iPhone tells it when it connects.
- **Who can read it:** your iPhone alone. The machine encrypts the notification with a key the phone made for it. Zutto's server and Apple pass it on, and see neither its text nor the name of a tab or a machine. What the server keeps is in the [privacy policy](https://zutto.sh/privacy). Whoever took that server over could show you false notifications, but read none, and a tap on a false one only opens the app.
- **To stop:** turn the switch off. A machine you remove from the app can no longer reach the phone once the app has told the server, and a machine your phone has not connected to for 60 days forgets it.

## Questions

<details>
<summary><b>How do I really stop everything?</b></summary>

Closing a tab ends its session. Zutto ▸ End All Sessions and Quit… ends all of them, and Zutto Agent with them.
</details>

<details>
<summary><b>What exactly survives a restart of my Mac?</b></summary>

No program survives a restart. At login, Zutto Agent starts each tab's shell again in the folder it was in, and types the line that resumes the Claude Code conversation that ran there. Turn that off with `tab-restore-claude-code-session = false`.

Other programs come back when you list them: Settings… ▸ General ▸ Also bring back, or `tab-restore-programs = lazygit, btop` in the config. A tab that ran one has it started again, with the arguments it had. Name a program by its own name, without its folder, and a script by its own name (`tui.py`); not by an alias for it (`lazygit`, not `lg`). Zutto goes by what the system says is running, so an alias or a function of yours is found as the program it starts. What does not come back: a program that had ended by itself, variables set in front of the command (`LG_X=1 lazygit`), what a function does after its program, a program that rewrites its own arguments (`npm run`), one that runs as another user (`sudo`, or `top` on a Mac), and one whose arguments have a backslash in them or make a line longer than 1000 characters. With arguments, the line is typed behind `command`, as in `command lazygit --debug`, so that an alias that added them does not add them twice; that is what your shell's history then reads; the tab's title leaves `command` out in zsh and bash. Zutto Agent keeps a listed program's arguments in a file that only you can read, and the line it types is in your shell's history, so do not list a program that you start with a password among its arguments. Not with `background-sessions = false`, and a Mac in your list follows its own config.
</details>

<details>
<summary><b>Can I have a terminal without the background part?</b></summary>

Yes: clear Zutto ▸ Settings… ▸ General ▸ Keep tabs running when Zutto quits, or write `background-sessions = false` in the config, and open Zutto again. Tabs then end with the app, as in any terminal, and nothing starts at login. This Mac's tabs do not split then; the tabs of your other machines still do.
</details>

<details>
<summary><b>How does Claude Code show pictures here, and how do I hide them?</b></summary>

Claude Code shows image thumbnails in its [fullscreen view](https://code.claude.com/docs/en/fullscreen), in terminals it knows. It does not know Zutto, so from 0.1.10 Zutto, and its agent on your other machines, sets `CLAUDE_CODE_FORCE_TERMINAL_IMAGES=1` in each shell it starts, unless the variable is there already. A session that was running before the update gets it once it is started again. Inside tmux or GNU screen you may see a box instead of a picture: for the pictures a mod draws, [Claude Code's documentation](https://code.claude.com/docs/en/plugins/mods/gallery#image-and-client) says not to set the variable inside GNU screen, inside tmux older than 3.3, in a tmux popup, or with tmux's `allow-passthrough` off. To hide them, put `export CLAUDE_CODE_IMAGE_THUMBNAILS=0` in your shell's profile: that is Claude Code's own setting, which its [documentation](https://code.claude.com/docs/en/env-vars) lists for 2.1.346 or later.

To copy a picture, from 0.1.11, right-click it with Shift held and choose Copy Image: Claude Code takes the right-click without Shift itself. The copy has the size Claude Code sent, not your file's, and a thumbnail is small: click it first, then copy the larger picture. It works in a tab on another machine, too, and with any program that shows pictures with the kitty graphics protocol.

When Zutto connects to a tab again, its text is there first and the pictures follow, those on the screen first, up to 8 MB for a tab, and up to 2 MB on the iPhone. That takes a session that was started by Zutto 0.1.10 or newer, or `zutto-session` 0.1.10 on a Linux machine. Pictures that a program draws at a place of its own, and not in placeholder cells as Claude Code does, do not come back, nor do Sixel and iTerm2 images and what was on the screen behind a full-screen program. The machine a tab runs on keeps its pictures in memory, up to 10 MB for each of the tab's two screens, the shell's and a full-screen program's, so up to 20 MB a tab.
</details>

<details>
<summary><b>Does Zutto send anything anywhere?</b></summary>

Almost nothing. There is no telemetry and no account. Once a day Zutto asks GitHub whether there is a new version: one small file from `gritse.github.io`, and the download from `github.com` when you choose to install. The request carries Zutto's version and nothing about you or your Mac. Turn it off with `auto-update = off`; Zutto ▸ Check for Updates… still works when you choose it. The only other connections are the `ssh` ones to the machines you list, and, only if you turn on [notifications in the iPhone app](#notifications-on-your-iphone), those with which your Macs and Linux machines send them, encrypted, to Zutto's server at `push.zutto.sh`. A program in a tab that asks to read your clipboard is shown to you first.
</details>

<details>
<summary><b>How do I update?</b></summary>

Zutto tells you when there is a new version, and installs it when you say so; or choose Zutto ▸ Check for Updates…. Your sessions keep running through it. The tabs that were open go on running on the version they were started with; Zutto ▸ Restart Sessions From Before the Update… starts them again on the new one, brings Claude Code and the programs you listed back, and ends anything else running in them. `auto-update-channel = beta` gets you versions that are still being tried out. From 0.1.1 or older, download the new release once and replace the app. From 0.1.4 on, and again from 0.1.6, the other machines in your list need the same version too: update Zutto on each Mac and open it once, and install the same version of `zutto-session` on each Linux machine. Until then their workspaces are not shown, and their sessions keep running.
</details>

## Building from source

You need Xcode 27 on macOS 27.

```sh
git clone https://github.com/gritse/zutto.git
cd zutto
open Zutto.xcodeproj    # set your team under Signing & Capabilities, then run the "Zutto" scheme
```

- The "Zutto (scratch)" scheme keeps its settings and sessions in `/tmp/zutto-scratch`, apart from your real ones.
- A Debug build looks for updates on `127.0.0.1:8377`, where nothing listens unless you serve a feed. A Release build looks where the official one does, and is offered the official release, which then replaces it.
- `ZuttoRelay/build.sh x86_64` (or `aarch64`) builds `zutto-session` for Linux, on a Mac or on Linux. It needs the swift.org toolchain and its static Linux SDK; the script says which. On a Mac it first checks that the two libraries an app for iOS is to link, the protocols and what an app does below its screens, still build for iOS, where Xcode has an iOS SDK (`build.sh --check-ios` does that alone).
- The project's rules for code and contributions are in `.claude/rules/`. Claude Code reads them, and so should you.

## License

Zutto is free software, licensed under the [GNU Affero General Public License v3.0](LICENSE).
