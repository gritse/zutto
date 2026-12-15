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
  <img alt="A Zutto window. The sidebar lists fifteen Claude Code sessions under three machines: This Mac, Studio Mac and build-server. A coloured dot on each says whether it is working, waiting for an answer or done." src="assets/screenshot-light.png">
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
      After a restart of your Mac, each tab starts again in its folder at login, and the tabs that ran Claude Code get <code>claude --resume</code> typed for them: the same conversation, no session ids to look up.
    </td>
  </tr>
</table>

## Also

- **Workspaces down the side, tabs across the top.** One workspace for each project or task, with its own name, icon and colour, and as many tabs as it needs. Drag tabs to reorder them or move them to another workspace, and drag workspaces to reorder the sidebar.
- **Your other machines in the same window.** Add another Mac or a Linux machine you reach with `ssh`. It gets its own section in the sidebar, with the same status dots, and its sessions keep running there when you disconnect. [How →](#other-machines)
- **Bring in what already runs.** File ▸ Import Claude Code Sessions… lists the Claude Code sessions running in your other terminals and resumes the ones you pick in Zutto tabs. Then quit them where they were.
- **Paste images into Claude Code**, also in a tab on another machine: Zutto sends the image there.
- **Configure it by asking.** Zutto ▸ Configure with Claude Code… opens Claude in Zutto's config folder. Say what you want changed.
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

To change a setting, choose Zutto ▸ Configure with Claude Code… and ask. Or press **⌘,** to edit `~/.config/zutto/config` yourself. In any Zutto tab:

```sh
zutto config --help          # the format and every setting
zutto config check           # find mistakes, by line
zutto reload                 # apply the file without restarting
```

## Other machines

List them in `~/.config/zutto/remotes.json`:

```json
[
  { "name": "Studio Mac", "destination": "studio", "kind": "mac" },
  { "name": "build-server", "destination": "me@build.example.com", "kind": "linux" }
]
```

- `name`: what the sidebar calls its section.
- `destination`: what you would type after `ssh`: a `Host` from `~/.ssh/config`, `user@host`, or a host name or address. Zutto runs your own `ssh`, so your keys, ports and jump hosts apply.
- `kind`: `mac` for a Mac with Zutto, `linux` for a Linux machine.

What each needs:

- **A Mac**: Zutto installed and opened there once. Its own Zutto Agent holds the sessions, and brings Claude Code back after a restart of that Mac.
- **A Linux machine**: the `zutto-session` program on a `PATH` that a command run through `ssh` sees. Each release has it for x86_64 and aarch64, of the same version as the app, which is the one to use with it. On that machine, with the version of your Zutto:

  ```sh
  curl -fsSL https://github.com/gritse/zutto/releases/download/v<version>/zutto-session-<version>-linux-$(uname -m).gz \
    | gunzip > zutto-session
  sudo install -m 755 zutto-session /usr/local/bin/
  ssh <destination> 'command -v zutto-session'    # from your Mac: Zutto will find it
  ```

  It carries the same build attestation as the app: `gh attestation verify zutto-session --repo gritse/zutto`. To build it yourself, see [below](#building-from-source).

  Its sessions survive quitting Zutto and a lost connection. After that machine restarts, each tab gets a fresh shell in the home folder, without Claude Code coming back (yet).

## Questions

<details>
<summary><b>How do I really stop everything?</b></summary>

Closing a tab ends its session. Zutto ▸ End All Sessions and Quit… ends all of them, and Zutto Agent with them.
</details>

<details>
<summary><b>What exactly survives a restart of my Mac?</b></summary>

No program survives a restart. At login, Zutto Agent starts each tab's shell again in the folder it was in, and types the line that resumes the Claude Code conversation that ran there. Turn that off with `tab-restore-claude-code-session = false`.
</details>

<details>
<summary><b>Can I have a terminal without the background part?</b></summary>

Yes: `background-sessions = false` in the config. Tabs then end with the app, as in any terminal, and nothing starts at login.
</details>

<details>
<summary><b>Does Zutto send anything anywhere?</b></summary>

Almost nothing. There is no telemetry and no account. Once a day Zutto asks GitHub whether there is a new version: one small file from `gritse.github.io`, and the download from `github.com` when you choose to install. The request carries Zutto's version and nothing about you or your Mac. Turn it off with `auto-update = off`; Zutto ▸ Check for Updates… still works when you choose it. The only other connections are the `ssh` ones to the machines you list. A program in a tab that asks to read your clipboard is shown to you first.
</details>

<details>
<summary><b>How do I update?</b></summary>

Zutto tells you when there is a new version, and installs it when you say so; or choose Zutto ▸ Check for Updates…. Your sessions keep running through it. `auto-update-channel = beta` gets you versions that are still being tried out. From 0.1.1 or older, download the new release once and replace the app.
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
- `ZuttoRelay/build.sh x86_64` (or `aarch64`) builds `zutto-session` for Linux. It needs the swift.org toolchain and its static Linux SDK; the script says which.
- The project's rules for code and contributions are in `.claude/rules/`. Claude Code reads them, and so should you.

## License

Zutto is free software, licensed under the [GNU Affero General Public License v3.0](LICENSE).
