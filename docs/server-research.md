# Server research: herdr, herdr-app, herdr-core, SwiftTerm

How Hangar could move its shells into a server process: one that keeps running when the app quits, runs on another machine over SSH, and brings Claude Code sessions back after a restart. What the herdr projects do, and which parts SwiftTerm already has.

## Status

- **Written on 2026-11-27 against Hangar at `d0d0ced`.** "Hangar today" means that commit.
- **Extended on 2026-11-28** with §9–§12: cheaper paths than the full server, what a tmux test showed, dtach, and the server's language. The goal agreed then: **remote Claude sessions that survive closing Hangar.**
- **Changed on 2026-12-02:** the server is built in steps, starting inside the app ("The plan in steps"). "The plan in short" and the decisions below describe where the steps could end, not what is built first.
- **Extended on 2026-12-02** with §12.2, after step 1 was built (#77): which questions the headless terminal answers. That table was run, in Hangar's unit tests and in the app.
- **Extended on 2026-12-03** with §12.3, after the repaint was built (#78): what the first paint is made of, and what it loses. Its table was run in unit tests on real `Terminal`s, with streams made at random and with what four real programs printed. §3.3 and §5.1 were corrected from it.
- **Extended on 2026-12-03** with §12.4, after the session protocol was built (#58): the frames, the messages, the hello, the credit and what ends a connection, as the code has them. Its examples are held by a unit test. §12.2 and §12.3 describe the relay before the protocol: where they say that the window calls the session side on the main actor, or that `WindowColors` carries SwiftTerm's `Color`, §12.4 is what holds now.
- **Extended on 2026-12-03** with §12.5, after the session process was built (#59): the program, how its descriptors are set up, the transport over them, signals and exit statuses, how the app starts it and why quitting leaves nothing, and what a tab does when its session is gone. §12.4 says in places that both ends of the protocol run inside the app, with a pipe in memory between them: since #59 the session's end runs in `hangar-session`, and the pipe in memory is for tests.
- **Extended on 2026-12-04** with §12.6 and §12.7, after sessions were made to outlive the app (#57, #75): the three commands of `hangar-session`, the socket, the server that serves one window after another, when a session is done, what a tab keeps of its session and how it finds it again, and what the #75 spike saw of macOS. §12.5 describes the step before: where it says `stdio`, that a session ends with the app, or that the session process is the app's child, §12.6 is what holds now. Its own "since #57" notes say where.
- **Extended on 2026-12-05** with §12.8, after `hangar-session` was built for Linux (#101): the package, what macOS and Linux do differently and where that is kept, the watch on a descriptor, the folder of named sessions and its lock, the log, and what was seen on a Linux machine. §12.1 to §12.6 describe the program on macOS: where they say that it does not build for Linux, or name a call that only macOS has, §12.8 says what stands there now.
- **Extended on 2026-12-06** with §12.10, after the daemon was built (#79): why a session on a Mac has to be Hangar's own program, the launch agent and how it is registered, the daemon and what it is asked, how the app decides between the daemon and starting a session itself, what a program in a session is to macOS's privacy, and what was seen on the QA VM. §12.5 to §12.7 describe the step before: where they say that `hangar-session` is inside Hangar.app, that the app has `hangar-session start` start a session, that a session is nobody's child, or that Force Quit and the Background App Activity switch end every session, §12.10 says what holds now. `hangar-session` is the tool for Linux machines and for tests.
- **The tmux findings in §10 were tested** locally in Hangar and on throwaway tmux servers (tmux 3.8, Claude Code 2.1.332). Nothing else in this file was run.
- **Nothing was built or run**: not the herdr projects, not SwiftTerm, not Hangar. The three herdr repos were cloned and only read. Points that depend on running code are marked **Check first**.
- **Of herdr-core, only the parts about viewers, the holder, queries, resume and machines were read.** Its CLI, templates and agent messaging were not.

| Source                         | Where                                    | Commit read            |
|--------------------------------|------------------------------------------|------------------------|
| herdr (TUI, herdr 1)           | `~/MyProjects/herdr`                     | `ee5bfb50`             |
| herdr-app (GUI, herdr 2)       | `~/MyProjects/herdr-app`                 | `91a5a55`              |
| herdr-core (server, `hc`)      | `~/MyProjects/herdr-core`                | `04b6df6` (v0.1.22)    |
| SwiftTerm `main`               | `~/Documents/XCode Apps/SwiftTerm`       | `a480ce6` (2026-11-25) |
| SwiftTerm `hangar` (Hangar's pin) | `origin/hangar`                       | `f89c403`              |

## The plan in short

```
Hangar.app ──(one local socket)──► hangard ──► hangar-holder ──► PTYs, shells, claude
                                      │
                                      └──(ssh box hangard connect)──► hangard on box ──► …
```

- **The holder** owns the PTYs and is every program's parent. It does no parsing and has no policy, and it rarely changes. It keeps a tail of recent output per terminal. (herdr-core, §3.1)
- **The server, `hangard`**, runs one SwiftTerm `Terminal` per terminal. It answers terminal queries, keeps the screen for repaints, tracks processes, Claude sessions and status, stores the layout, and does the resume after a restart. It can be updated or crash without killing programs.
- **The app** keeps a `TerminalView` per tab, fed with the bytes the server relays (option A, §5). It talks only to the local server. Remote machines are reached server to server.
- **Option B**, frames drawn by `TerminalRenderView`, stays possible later (§6). The server barely changes between A and B.

## The plan in steps

Agreed on 2026-12-02. Instead of building the full server first, the relay is built in steps. Each changes one thing and is tested in the real app before the next.

| Step | Milestone | What changes | Issues |
|------|-----------|--------------|--------|
| 1 | 0.3.1 | In the app, behind `experimental-relay`: a tab's output goes through a headless `Terminal` that answers questions, then to the window. The view is a `TerminalView` fed with bytes, and can be rebuilt from the headless terminal at any time | #77, #78, #76, #22 |
| 2 | 0.4 | The PTY and the headless terminal move into `hangar-session`, one process per tab, which the app talks to over stdin and stdout. Only the transport changes | #59, #58 |
| 3 | 0.4 | `hangar-session` is detached like a tmux session and listens on a Unix socket. Quitting leaves it running, and the app attaches again at launch. Built as §12.6: the app has `hangar-session start` start each session, which is then nobody's child, and a tab keeps its session's id in the layout. Force Quit, the Dock's "Stop Running in Background" and the Background App Activity switch end every session (§12.7), which is accepted for 0.4. What the quit and close questions say of sessions is #61 | #57, #75, #61 |
| 4 | 0.5 | The same over ssh: `ssh host hangar-session connect <socket>`. Process and Claude tracking run next to the shells | #16, #60, #62 |
| 5 | 0.4.1 | On this Mac, one daemon that the system keeps (a launch agent registered with `SMAppService`) starts the sessions, each still a process of its own. Built as §12.10: sessions live through Force Quit, and their programs keep Hangar's privacy permissions after Hangar has quit. A daemon on a remote machine, and work done once per machine, stay for later | #79 |

What this changes from the plan above:

- **No holder and no single server to begin with.** Each session is a process of its own, as with dtach (§11), so a crash ends one session. An update of the app leaves running sessions on the old executable until they end, so the protocol carries a version from step 2.
- **The hard parts are tested first, without a process boundary:** answering questions and leaving them out of what the window gets (§3.2), the repaint (§5.1), and marking the window's replies (§4.2).
- **Process tracking.** From step 2 the app no longer holds the PTY. The session process reports the shell's pid and its foreground process group, and the app inspects those pids as before. On a remote machine the tracking has to run next to the shells (step 4, §7).
- **The protocol** is herdr-core's framing (§2.2, §3), with one window per session.
- **Deferred to step 5:** decisions 3 (a holder), 4 (layout in the server) and 6 (several windows on one tab). Decision 8 is settled: neither tmux nor dtach, but Hangar's own session process, which is dtach plus a headless terminal.

## Decisions to make

| # | Decision | Options | Leaning |
|---|----------|---------|---------|
| 1 | What the app receives | bytes into a local emulator (A) or cell frames (B) | A first: herdr-app does the same (§2.1), and it works on the current SwiftTerm pin |
| 2 | Who answers terminal queries | server, viewer, or whoever is attached | Server answers and strips answered queries from the stream; viewers tag their few replies (§3.2) |
| 3 | A holder process under the server | yes / no | Yes, if the server is meant to update without killing shells (§3.1) |
| 4 | Where the layout lives | app, or server as a versioned document | Server (§3.6) |
| 5 | How Claude resume is learned on a remote | hook on the remote, `claude agents --json` run by the server, program-reported OSC | Server-side, same logic as today's `ClaudeAgentsListing`, plus a hook (§7) |
| 6 | Several Macs on one tab | one owner with takeover, or "last active sets the size" | "Last active", with observers repainted on resize (§3.4) |
| 7 | Server language and platform | Swift + SwiftTerm, Rust + libghostty-vt, Go | **Decided: Swift.** SwiftTerm builds and runs on Linux with the static SDK (§12.1) |
| 8 | What keeps remote Claude alive first | tmux, dtach, own server | Not tmux: it hides status and keys (§10). Try dtach (§11) before building a server |

## 1. herdr (TUI, herdr 1)

A terminal multiplexer written in Rust. It runs as a TUI inside another terminal. Its remote feature: a local herdr draws the UI, and a herdr server on the remote machine owns the panes.

### 1.1 The remote server is a detached daemon

- On the remote, the bridge starts `herdr server` if it isn't listening (`src/remote/host.rs`, `ensure_remote_server_running`).
- The server is spawned with stdio on `/dev/null` and `setsid()` in `pre_exec` (`src/platform/mod.rs:411`). It ignores SIGHUP (`src/platform/unix_common.rs:354`).
- On macOS it moves out of the SSH session's launchd context into the user's (`src/platform/macos/bootstrap.rs`), so it survives the SSH session that started it.

### 1.2 SSH is only a pipe

- Locally, herdr runs `ssh -T -C <target> "<herdr> remote-client-bridge"` with piped stdio (`src/remote/attach.rs:3259`, `bridge_connection`). The remote end connects the pipe to the server's socket.
- The remote command prints `herdr-remote-output-ready:1` before the protocol starts. The client discards everything before it, so MOTD and shell-rc noise don't corrupt the protocol (`discard_remote_output_preamble`).
- **Managed SSH config** (`write_managed_ssh_config`, `attach.rs:3158`): a temporary config that includes the user's `~/.ssh/config` first, then adds `ServerAliveInterval 15` / `ServerAliveCountMax 4` as fallbacks. A private ControlMaster socket (`-S`, `ControlMaster=auto`, `ControlPersist=600`) lets setup, the bridge and API calls share one authentication (`apply_managed_ssh_options`, `attach.rs:1421`).
- **Background reconnects never prompt:** `BatchMode=yes`, `NumberOfPasswordPrompts=0`, `StrictHostKeyChecking=yes`, `ConnectTimeout=10` (`apply_noninteractive_ssh_options`, `attach.rs:1403`). An authentication failure shows `! auth`, and the user fixes it with `herdr machine reconnect` in a terminal.

### 1.3 Reconnects

`src/client/endpoint/supervisor.rs` and `health.rs`:

- Heartbeat every 5 s when quiet; no reply within 10 s means the connection is dead. Without it, a half-open TCP connection would stay "Online".
- Retry backoff from 0.5 s up to 120 s. A connection must stay healthy for 60 s before the backoff resets. After sleep or wake, there's a 2 s fast retry.
- A disconnected machine keeps its last state on screen, dimmed, with input disabled until a fresh snapshot arrives.
- The remote bridge exits after 60 s without traffic. The server and panes keep running.

### 1.4 What travels: frames

The server parses PTY output with libghostty-vt and sends either semantic frames or pre-diffed ANSI (`src/protocol/wire.rs:43`, `RenderEncoding`). The client never replays missed output; it gets the current screen.

### 1.5 Several clients

`tab_geometry_controllers` (`src/server/headless/client_views.rs`) maps each tab to the client that controls its size. The last client to type, use the mouse, switch to the tab, or gain window focus (when no other viewer has focus) takes control. Other clients get frames at the controller's size. Clients aren't emulators, so only the server answers queries.

### 1.6 Resume

- `herdr integration install claude` adds a `SessionStart` hook to Claude Code's settings on the machine where Claude runs (`src/integration/assets/claude/herdr-agent-state.sh`).
- Each pane gets `HERDR_PANE_ID`. The hook reads `session_id` and `transcript_path` from the hook input and calls `herdr pane report-agent-session $HERDR_PANE_ID --agent claude --agent-session-id <id>`.
- The server stores that in `session.json` with the layout and cwd. After a server restart, it rebuilds panes in their saved folders and runs `claude --resume <id>`, after a client attaches with its size and theme.
- After a reboot the server is down until something reconnects. The bridge then starts it, and it restores and resumes.
- Agent forwarding: each bridge registers its `SSH_AUTH_SOCK` with the server (`src/remote/ssh_agent.rs`). Panes get a stable agent socket that points to whichever live connection has an agent.

## 2. herdr-app (GUI, herdr 2)

A native GUI built on GPUI (Zed's UI framework). It's a client of herdr-core: "The window arranges terminals. The core runs them." (README).

### 2.1 The GUI runs its own emulator on relayed bytes

`src/vt.rs`: "libghostty-vt fed with the relayed bytes, read back as frames to draw, and asked to encode keys and mouse input." `src/terminal.rs`: "bytes in from the core, frames drawn with GPUI, keys and mouse encoded by libghostty-vt and sent back."

So herdr moved from frames (herdr 1, a TUI) to bytes (herdr 2, a GUI). That's option A.

### 2.2 One framed connection

`src/hc.rs`: the app runs `hc connect` (which starts the core if needed) and talks over its stdin and stdout. Frames are `[channel u32 LE][kind u8][len u32 LE][payload]`. Channel 0 carries JSON-RPC; each attached terminal and the event stream get their own channel. Frame kinds: `DATA`, `CREDIT`, `CLOSE`, `RESIZE`, `FOCUS`, `FACTS`, `AUTOMATIC_INPUT`.

- **Attach:** `terminal.attach {terminal, cols, rows, history: 2000, display}` (`hc.rs:498`). "The core repaints the whole screen (and history) on attach."
- **Replies:** the emulator's replies come out separately (`vt.take_replies()`) and go back as `AUTOMATIC_INPUT`, not `DATA` (`hc.rs:523`).
- **Facts:** the window's colours and cell size go to the core as `FACTS`, and again when they change (`hc.rs`, `facts`).
- **Flow control:** the window returns credit as it consumes bytes (`terminal.rs:584`). It processes output in 6 ms slices per turn (`OUTPUT_TIME_PER_TURN`), so floods don't freeze the UI.
- **Reconnect:** a dropped connection gives `Stream::Lost`, and the pane reattaches to the same address on a new connection (`terminal.rs:368`).

### 2.3 No SSH in the app

The app connects only to the local core. Remote terminals have addresses like `vps/t7`, and `terminal.run` takes `on: <machine>` (`hc.rs:469`). The local core relays everything.

### 2.4 Layout in the core

`src/mirror.rs`: "Machine-owned layout documents and this screen's private view". Spaces, tabs and splits live in each machine's core. Connected windows share them and keep their own focus and zoom.

### 2.5 Resume

README: after a reboot or core crash, kept panes come back in their last folders. A program that reports OSC 7577 is restarted with its own command; other panes get a fresh shell. Claude Code doesn't report OSC 7577, so by the README Claude panes come back as shells. The app's mods weren't checked for a workaround.

## 3. herdr-core (server, `hc`)

"Core draws nothing." The protocol spec is `schema/README.md`, plus `hc.openrpc.json` generated from the Rust types. A test fails on any change that would break a released client.

### 3.1 The holder: a process that owns the PTYs

`crates/herdr-core/src/holder.rs`: "owns every PTY, is every program's parent, always reads output. Spawn, pump, resize, signal, reap. No parsing, no policy. It keeps a ~1 MB tail per terminal so a core that crashed can rebuild screens, and restarts a crashed core itself."

- Core ↔ holder wire (`holder_proto.rs`): `[kind u8][terminal u32 LE][len u32 LE][payload]`. From the core: `HELLO`, `SPAWN`, `INPUT`, `RESIZE`, `SIGNAL`, `RELEASE`, `GOODBYE`, `FOREGROUND`, `DRAIN`. From the holder: `WELCOME`, `TAIL`, `OUTPUT`, `SPAWNED`, `SPAWN_FAILED`, `EXITED`.
- Input goes through a thread per terminal: "a program that stops reading blocks only itself". Output to a slow core queues up to 8 MB before programs have to wait.
- **Updating the core:** `hc update` and `hc server restart` keep programs running. The new core restores each screen from its saved emulator snapshot (`Screen::restore`, `runtime.rs:237`), then replays the holder's tail from the saved offset.
- **Updating the holder:** an old holder gets `DRAIN`: it takes no new terminals and exits once its last one is gone.

### 3.2 Queries: answered by the core and stripped from the stream

`relay.rs`:

- "Every byte reaches the screen. Viewers get every byte too, except queries the screen answered itself: a viewer seeing them would answer a second time."
- The core answers from the viewer's `FACTS` (`viewers.rs`, `Display`: colours, cell size).
- **Images go the other way:** the core's screen takes kitty graphics (they move the cursor) but its replies are dropped; a viewer that can show them answers. The core's DA1 reply after an image query waits up to 100 ms (`HC_IMAGE_ANSWER_MS`) for the viewer's answer, because programs read replies in order.
- The viewer's replies (images, mode 2048 reports, XTGETTCAP) are `AUTOMATIC_INPUT`. They reach the program unchanged but don't count as activity, so they don't take size ownership. The spec: "Tag replies at their source, never by inspecting their bytes." Support is negotiated (`hello.features`, `automatic_input: true` on attach); without it, viewers send `DATA`.

### 3.3 First paint and flow control

- **Paint** (`viewers.rs` 497–520 and `ghostty-vt/src/lib.rs` 707–753 at `d214843`):
  1. `CAN` (0x18), because the viewer's parser may be mid-sequence
  2. a soft reset, and every mouse, focus, paste and key mode turned off, so that a viewer that missed an "off" ends up with the screen's own modes
  3. up to `history` scrollback lines
  4. the screen with modes, cursor and title. With a full-screen program, the primary screen behind it first: the formatter shows only the active screen, so the core restores a snapshot of the terminal, leaves the alternate screen in the copy, and paints that
  5. win32-input-mode state
  6. status records
  7. any escape sequence the core has only half received
- **For SwiftTerm, `CAN` is not enough** (§12.2), and the half sequence cannot be read. Hangar's paint starts with `SUB` and `ESC \` and cuts the sequence short on both sides (§12.3).
- **Credit:** a stream starts with 256 KiB of credit, and the viewer returns credit for what it consumed. A viewer more than 4 MiB behind gets a fresh paint instead of the backlog. A stalled stream never blocks channel 0 or other streams.
- **Snapshots:** the emulator can save a full binary snapshot, including a half-received escape sequence (`snapshot()`), and restore it (`restore()`). That's what core restarts use.

### 3.4 Several viewers

- "The last active viewer sets the size (active: it attached, typed, resized or gained focus); `observe` viewers never type or resize."
- **Observers** can opt into `resize_notifications`. When the grid changes, pending output is replaced by `RESIZE` followed by a full paint starting with `CAN`. That's how a viewer's emulator stays at the right size.

### 3.5 Machines

`docs/machines.md`:

- `hc connect` speaks the same protocol over stdin and stdout, so `ssh box hc connect` is a remote core.
- `hc machine add` connects by SSH and, after asking, copies hc to the remote if it's missing or too old.
- Events from remote cores arrive in the local stream with addresses as seen from here (`rohan/t7`). When a machine comes back, its changed terminals arrive as `created` again.
- On Linux with systemd, hc turns on lingering so the remote core survives logout. `hc machine ls` shows `! stops at logout` when it can't.

### 3.6 Documents

`doc.get` / `doc.set {name, value, version}`: opaque JSON up to 1 MiB, stored atomically in `docs.json`. A write must match the current version, otherwise it fails with `conflict`. Changes arrive as `doc` events. The core never reads the contents; herdr-app keeps its layout there.

### 3.7 Kept terminals, resume, status

- **Kept terminals:** `--keep` keeps a lost terminal's record. It comes back as a fresh shell in its last observed folder; "the original command is never re-run". Failed restarts back off 1.5, 3, 6, 12, 30, then 60 s.
- **Resume:** OSC 7577 reports are authenticated with pid, time and a MAC over a token the core gives the program (`resume/protocol.rs`). Text that happens to contain the sequence can't make the core run anything.
- **Status:** OSC 7501, the Program Status Protocol (`idle`, `working`, `done`, `blocked`, `error`). "hc never infers status from the screen." The only Claude Code mention in the Rust code is a test fixture (`status.rs:239`).
- **Optional:** `restore_screen = true` shows a lost program's last screen above the new shell.

## 4. SwiftTerm

### 4.1 What exists

| Piece | File | Use | On `hangar` |
|-------|------|-----|-------------|
| `HeadlessTerminal` | `HeadlessTerminal.swift` | PTY + process + `Terminal`, no view. From 2020 (`fc1eae6`) | Yes |
| Linux build | `Package.swift` | On Linux, `Apple/`, `Mac/`, `iOS/` are left out; `HeadlessTerminal` is excluded only on iOS, Windows, WASI and Android. **Check first:** never built | Yes |
| `contentSnapshot(region:)` + `ansiRepresentation()` | `TerminalContentSnapshot.swift:229` | ANSI that repaints contents. "This restores contents only": not cursor, modes, margins or the active buffer | Yes (`b7f9ea4`, 2026-10-30) |
| `TerminalInputStateSnapshot` | `TerminalContentSnapshot.swift` | Alternate buffer, app cursor and keypad, bracketed paste, mouse mode, kitty flags, focus reports | Yes |
| `makeRenderSnapshot(scope: .dirty)` | `Terminal.swift:8257`, `Portable/TerminalRenderSnapshot.swift` | Changed rows with cells, cursor, palette, `synchronizedOutputActive` | Yes |
| Host input on `Terminal` | `TerminalWebInput.swift` | `sendHostKey`, `sendHostText`, `sendHostTextPaste`, `hostInputModes`, `completeClipboardRead` (`ec1a0ca`, 2026-09-12) | Yes |
| Host mouse and focus | `Terminal.swift:9524`, `:1035`; `TerminalMouseInput.swift` | `sendHostMouse`, `setTerminalFocus` | Yes |
| `TerminalView` without a process | `Apple/AppleTerminalView.swift:1400` | `feed(byteArray:)` in; delegate `send` and `sizeChanged` out | Yes |
| `TerminalKeyboardRouter` | `Mac/MacKeyboardRouter.swift` | AppKit keys → bytes or `sendHostKey` events, for "a view whose terminal runs somewhere else" | No (`be13b66`, 2026-11-08) |
| `TerminalRenderView` + `TerminalExternalFrame` | `Mac/MacTerminalRenderView.swift`, `Apple/TerminalExternalFrame.swift` | Draws frames from another process. "Does no terminal emulation and handles no input" | No (`be13b66`) |
| `TerminalRowStore` | `TerminalRowStore.swift` | Builds `BufferLine`s from outside data (`makeLine`, `setCell`, `setLineState`) | No (`be13b66`) |

### 4.2 Replies and typing go through the same delegate

`sendResponse` (`Terminal.swift:7980`) and `sendUserInput` (`:3131`) both call `tdel?.send`. `TerminalView` forwards both through one `send(source:data:)`. So the app can't tell its query replies from typing.

With the server stripping answered queries (§3.2), few replies are left on the app side. They still need tagging as `AUTOMATIC_INPUT`, which needs a small patch to the fork: a separate delegate method for replies.

### 4.3 The fork

- `hangar` branched from `main` at `282c3c3` (2026-11-06). It has 2 commits of its own (caret blink while typing, Ghostty-style wheel and pointer), and `main` is 55 commits ahead. Fork `main` matched upstream at `a480ce6`. **Since rebased:** on 2026-12-02 Hangar pins `6d86d9f`, upstream `main` at `0dfacba` (2026-12-01) plus the same 2 commits.
- **Upstream pace:** about 60–80 commits a month since September (229 in August). Miguel de Icaza wrote 116 of about 160 commits since 2026-09-01. Releases: v1.20.0 (08-18), then 1.99.0–1.99.4 between 10-08 and 11-24. A 2.0 looks close, and the external-render APIs are under three weeks old.
- **Upkeep:** rebase `hangar` on each 1.99.x tag, and try to upstream the 2 patches and the reply-delegate patch.
- **`metal-ime-caret`** (`cd7fbd8`): fixes IME marked text and the candidate window drawing at (0,0) under Metal. `hangar` has the regression (`0e88ce9d`), but Hangar doesn't call `setUseMetal`.

## 5. Option A for Hangar: bytes into the app's `TerminalView`

**Server:** one `Terminal` per terminal, fed from the holder. It answers queries and strips them; viewers get the rest of the bytes.

**App:** `HangarTerminalView` subclasses `TerminalView` instead of `LocalProcessTerminalView`. Bytes go into `feed`; `send`, `sizeChanged` and focus go to the server.

### 5.1 Attach

1. The app sends terminal id, size, history and `FACTS`.
2. Under the lock that the output path also takes, the server resizes, builds the paint and adds the viewer. The paint covers bytes up to N, and the stream starts at N+1.
3. The app feeds the paint, then the stream.

The paint, as Hangar builds it (#78, §12.3):
1. `SUB` and `ESC \`, not `CAN`: `CAN` does not take SwiftTerm's parser out of a `CSI` (§12.2), and `SUB` alone does not make it drop half a character
2. `ansiRepresentation()` of the normal buffer, scrollback and screen
3. with a full-screen program, the switch to the alternate screen and `ansiRepresentation()` of that buffer: one call covers one buffer
4. the colours, the saved cursor, the margins, the cursor and the pen
5. the modes, which the headless terminal is asked for with DECRQM: `TerminalInputStateSnapshot` has seven of them, and not how the mouse is reported
6. title, directory and status

Step 2 above became "between two inputs of the relay's actor" in place of a lock, and the paint is built at the size the headless terminal has: the window sends its size as it does at any other time.

**Checked:** what `ansiRepresentation()` leaves out and the paint adds, and what stays lost, is the table in §12.3.

### 5.2 While attached

- **Output:** the same bytes reach both emulators, minus the queries the server answered.
- **Input:** `DATA` from the app goes to the PTY; tagged replies go as `AUTOMATIC_INPUT`.
- **Credit:** about 256 KiB of starting credit; a viewer too far behind gets a new paint.

### 5.3 Disconnect and reconnect

- **The server** notices the drop (socket closed, heartbeat timeout), removes the viewer and keeps parsing. Programs keep running.
- **The app** keeps the last screen dimmed and read-only.
- **Reconnect** is attach again: the app clears its `TerminalView` and gets a fresh paint. Nothing is replayed.

### 5.4 Several viewers

The last active viewer sets the size. Other viewers' emulators must be at the same size, so they get `RESIZE` followed by a fresh paint (§3.4). Replies don't take ownership because they're tagged.

### 5.5 Costs

- Two emulators parse the same output.
- A fast-printing program sends every byte over SSH. Credit and repaint-when-behind keep that bounded.

## 6. Option B for Hangar: frames into `TerminalRenderView`

**Server:** `makeRenderSnapshot(scope: .dirty)` → encode changed rows → send → clear the dirty range. It sends a full frame on attach and resize, rate-limited, and only for terminals someone is looking at. Input arrives as events: `sendHostKey`, `sendHostText`, `sendHostTextPaste`, `sendHostMouse`, `setTerminalFocus`. Only the server's emulator exists, so it answers every query. Clipboard reads (OSC 52) are forwarded to the app and completed with `completeClipboardRead`.

**App:**
- A `TabMirror` holds a `TerminalRowStore` and answers `withFrame` with a `TerminalExternalFrame`. Its tables only grow, so it rebuilds into a new store when `isNearCapacity` is true.
- A `TerminalRenderView` subclass that conforms to `TerminalKeyboardHost` and owns a `TerminalKeyboardRouter`.

**Already in SwiftTerm:** drawing (CoreGraphics and Metal, caret, bidi, selection highlight, images, hit testing with `cell(at:)`) and keyboard input.

**Hangar would build:**
- selection logic: drag, word, line, copy (`SelectionService` needs a real `Terminal`)
- scrollback: `topLine`, history fetch, scroller
- find and links
- the mouse glue (events → cell → server)
- `NSTextInputClient` and the marked-text overlay

**Needs** `hangar` moved onto current `main`.

## 7. What moves into the server

| Hangar today | Where it runs now | In the server |
|--------------|-------------------|---------------|
| `ProcessInspector.foregroundProgram` (`Terminal/ProcessInspector.swift:44`), `tcgetpgrp` on the local PTY | App | On the server's own PTY, reported as an event (herdr-core reads the foreground about twice a second) |
| `ClaudeAgentsListing`: `claude agents --json`, matched by local pid | App | Server, on the machine where Claude runs |
| `hasTranscript(of:in:)` under the local `~/.claude/projects` | App | Server |
| `ClaudeSession` resume command, `claude --resume <id>` | App, through the tabs reducer | Server, after a restart, once a viewer has given size and theme |
| `programStatusChanged` from SwiftTerm's parser | App | The server's `Terminal`, sent as status events, so background tabs report while the app is closed |
| Saved layout (`Layout/`) | App | Server document; the app keeps window state |

Over SSH, the app-side versions break: the foreground program is always `ssh`, and `claude agents --json` sees only local sessions.

A hook like herdr 1's (§1.6) gives the session id directly: a `SessionStart` hook reads `session_id` and reports it with the terminal's id from the environment. That works the same on a remote and with the app closed.

## 8. Smaller points to take

- **Process lifetime:** `setsid`, ignore SIGHUP, and on macOS adopt the user's launchd context (herdr's `bootstrap.rs`) or use a LaunchAgent.
- **Remote bootstrap:** a ready marker before the protocol starts, to skip shell noise.
- **SSH config:** a managed temporary config with the user's config included first, keepalives as fallbacks, a private ControlMaster, and `BatchMode` for background reconnects.
- **Linux:** systemd lingering, so the remote server survives logout.
- **Protocol stability:** a spec generated from the types, and a test against the last released API.
- **Protocol versions:** negotiated features (`hello.features`) instead of matching versions.

## 9. Cheaper paths than the full server

The plan above follows herdr-core, which is a month old (first commit 2026-10-23, v0.1.22, 246 commits). Hangar needs far less. Most of these can be dropped: the holder, several viewers, server-to-server machines, frames, layout documents.

| Path | What Hangar builds | What it gives | Size |
|------|--------------------|---------------|------|
| **tmux on the remote** | Remote tabs start `ssh -t host tmux new -A -s hangar-<tab>`; reconnect with backoff; managed SSH config; kill the session when the tab is closed on purpose | Shells and Claude survive dropped connections and closing Hangar | Small. But see §10: tmux hides status and keys |
| **dtach on the remote** | The same as tmux | The same, without tmux's limits; no screen restore (§11) | Small |
| **A minimal `hangard`, local only first** | One `HeadlessTerminal` per tab behind a Unix socket; attach = `ansiRepresentation()` + modes, then bytes; the app answers queries while attached, the server when not; one viewer per tab; no holder; no credit | Shells survive closing Hangar; `ProcessInspector` and `claude agents` keep working because they run next to the PTYs; remote later via `ssh host hangard connect` | Medium: roughly one to two thousand lines plus the switch from `LocalProcessTerminalView` to `TerminalView` |
| **herdr-core (`hc`) as the server** | A Swift client of its framed protocol (herdr-app's `hc.rs` is 848 lines); Claude resume on `restarted` events | Everything in §3 | Medium, but depends on a young preview protocol and someone else's binary on every machine. Apache-2.0 |

### What the tmux path changes in Hangar

- **Host on the workspace:** an optional SSH host on `Workspace`, saved in `SavedWorkspace`; its tabs open there.
- **Start command:** `TerminalSession.startShell` (`Terminal/TerminalSession.swift:82`) runs `ssh -t <host> -o ServerAliveInterval=15 -o ServerAliveCountMax=4 tmux -L hangar new-session -A -s hangar-<tab> -c <dir>`. `-A` attaches or creates, so restore needs nothing new: `SavedTab` already has the number and directory.
- **Its own tmux server:** `-L hangar -f <Hangar's config>` gives Hangar server-wide options without touching the user's tmux.
- **Closing a tab on purpose** also runs `ssh <host> tmux -L hangar kill-session -t hangar-<tab>`; quitting Hangar doesn't.
- **A dropped connection:** `ssh` exiting with an error shows "disconnected" and reconnects instead of ending the tab.
- **Lost over SSH:** Claude detection and process-based status (the foreground is always `ssh`), resume after the remote reboots, Hangar's own scrollback (history lives in tmux), and the close prompt (a remote tab always looks busy).

## 10. tmux tested: what works and what doesn't

Tested on 2026-11-28 with tmux 3.8 inside Hangar, and on throwaway servers (`tmux -L colortest`). The config is `~/Dotfiles/tmux/.config/tmux/tmux.conf`, linked to `~/.config/tmux` with stow.

| Problem | Cause | Fix | State |
|---------|-------|-----|-------|
| Green bar at the bottom | tmux's default status line | `set -g status off` | Fixed |
| Tab title shows the folder | tmux keeps program titles | `set -g set-titles on`, `set-titles-string "#T"` | Fixed: the tab shows `✳ Claude Code` |
| Dull colours | Claude caps itself at 256 colours whenever `TMUX` or `STY` is set: `if(s.CLAUDE_CODE_TMUX_TRUECOLOR)return;if((s.TMUX\|\|s.STY)&&a.level>2)a.level=2`. The logo became palette 174 (`#d78787`) instead of `#d77757`. `COLORTERM=truecolor` and `FORCE_COLOR=3` don't change it | `set-environment -g CLAUDE_CODE_TMUX_TRUECOLOR 1` (plus `COLORTERM truecolor`, `terminal-features xterm-256color:RGB`) | Fixed: logo drawn as `38;2;215;119;87` |
| Shift+Enter submits instead of a new line | tmux asks the outer terminal for extended keys only in xterm's modifyOtherKeys format; SwiftTerm only speaks the kitty keyboard protocol, so tmux never learns Shift was held | Hangar keybind `shift+enter=text:\n` in `~/.config/hangar/config`: a line feed, which Claude treats as a new line and tmux passes through. In zsh, Shift+Enter then acts like Enter | Worked around |
| No status dot from Claude | Claude probes `OSC 7501 ; ?` at startup and sends status only if the terminal replies. tmux doesn't know OSC 7501, so the probe never reaches Hangar and Claude records "no reply to OSC 7501 ; ?". No `CLAUDE_CODE_*` variable overrides it. tmux would also drop the status sequence: only `\ePtmux;…\e\\`-wrapped sequences pass (`allow-passthrough`) | Only workarounds: Claude hooks that write a wrapped OSC 7501 to the terminal when `$TMUX` is set, or Hangar reading the title | Open |
| Images | Claude's own probe: "tmux images: kitty no" | none in tmux | Not available |

What still gets through: the title and the bell (tmux forwards it by default).

**Conclusion:** tmux is a full emulator between Claude and Hangar, so Hangar only ever sees what tmux supports. Colours and Shift+Enter can be worked around, but status, kitty keys and images can't, and every new SwiftTerm feature would be hidden the same way. tmux isn't the foundation for this.

## 11. dtach or abduco: persistence without an emulator in between

dtach keeps a program running detached, like tmux, but parses nothing. It passes bytes through untouched. While attached, Claude talks straight to Hangar's SwiftTerm: status, kitty keys and colours work natively, and Claude's startup probes get Hangar's answers.

What it gives up:
- **No screen restore.** On reattach it can only ask the program to redraw (`dtach -r winch` sends SIGWINCH, `-r ctrl_l` sends Ctrl+L). Claude redraws its UI; the shell scrollback from before the detach is gone. **Check first:** how clean Claude's redraw is.
- **Nobody answers while detached.** A program probing the terminal then gets no reply. Claude probes mostly at startup, when attached.
- **Status changes while detached are lost.** Hangar sees the current status only after the next change.

The Hangar side is the same as for tmux (§9). Not installed on this Mac. **Check first** on the remote it would run on.

A minimal `hangard` (§9) fixes exactly these three gaps (repaint, answers while detached, status kept), so dtach is a stepping stone: the Hangar side barely changes when the remote command becomes `hangard`.

## 12. The server's language

In option A the app only receives bytes, so the client doesn't care what the server is written in. But the server still needs an emulator of its own:

1. **Repaint on attach**, rebuilding the screen as the client's SwiftTerm would have drawn it
2. **Answers to queries while detached**, and stripping the ones it answered: device attributes, `CSI ? u`, Claude's `OSC 7501 ; ?`
3. **Status and title** (OSC 7501, OSC 0/2) for background tabs
4. **Processes and Claude:** foreground program, `claude agents --json`, resume

The server's emulator should behave like the client's. Where they differ, bugs appear only on reconnect:
- **Character widths:** a misaligned repaint
- **Query answers:** a server claiming support the client lacks, or the reverse, makes Claude configure itself wrongly
- **Modes to restore:** the kitty flag stack, bracketed paste, mouse modes

| | Swift + SwiftTerm | Rust + libghostty-vt (herdr's choice) | Go |
|---|---|---|---|
| Emulator | the client's own: widths, modes and query answers match by construction | excellent, but a second emulator to keep in line with SwiftTerm | no mature library; write or port one |
| Repaint | `ansiRepresentation()` + `TerminalInputStateSnapshot` | `paint()` (herdr-core) | build it |
| OSC 7501 | parsed; Hangar uses it today | parsed (herdr-core) | build it |
| Reuse of Hangar code | `ClaudeAgentsListing`, `ClaudeSession`, models and tests move over largely as they are | rewrite | rewrite |
| Linux binary | Swift's static Linux SDK (musl): one static file. Works for SwiftTerm (§12.1), 58 MB stripped | easy, static | easiest |
| Daemon tooling | fine: structured concurrency, Foundation or NIO sockets | best (tokio) | very good |

**Decided: Swift.** The server's hard parts already exist in Swift, and one emulator on both sides removes a class of reconnect bugs. The spike below showed that SwiftTerm builds and runs on Linux, so the fallback, Rust with libghostty-vt, isn't needed. Parts of Hangar that still need a Linux version: `ProcessInspector` (macOS process APIs → `/proc`; `tcgetpgrp` is fine).

### 12.1 The Linux spike (#22)

Run on 2026-12-02. A small SwiftPM executable, depending on the fork at Hangar's pin `6d86d9f`:

1. starts `/bin/bash -c <script>` on a PTY through `HeadlessTerminal`
2. lets the script print bold red, truecolor, wide CJK, an emoji and a combining character
3. has the script send `CSI c` (DA1) and read the reply from the PTY, which SwiftTerm has to answer
4. resizes from the host side (`terminal.resize(cols: 100, rows: 30)` and `process.updateWindowSize`), then the script prints `stty size`
5. types `hello from host\r` with `HeadlessTerminal.send`, which the script `read`s
6. after the script exits, prints `terminalContentSnapshot(region: .all).ansiRepresentation()` and `terminalInputStateSnapshot()`

| | macOS | Linux |
|---|---|---|
| Toolchain | Xcode 27.2, Swift 6.4.2 | swift.org 6.4.2 toolchain and static Linux SDK 0.1.0 (`x86_64-swift-linux-musl`), cross-compiled on the macOS VM with `SWIFTTERM_EXCLUDE_APPLE=1` |
| Ran on | macOS 27.2 VM, arm64 | the LXC sandbox, Ubuntu 26.04, x86_64 |
| Build | clean, no source warnings | clean, no source warnings. Only `ld` deployment-target warnings for the build-info plugin's host tool |
| Binary | 5.9 MB Mach-O | static ELF. 150 MB with debug info, 58 MB stripped, 22.5 MB gzipped |
| Shell on a PTY | works | works |
| DA1 answered | `\E[?65;4;1;2;6;21;22;17;28c` | the same |
| Resize reaches the PTY | `25 80` → `30 100` | the same |
| Host input reaches the shell | yes | yes |
| `ansiRepresentation()` | 7157 bytes | 7157 bytes, identical apart from the `uname` line |
| Input state after the run | bracketed paste on (set by the script), 100×30 | the same |
| Repeated runs | — | 10 of 10 pass; 2.7 s each, mostly the script's sleeps; 28 MB peak RSS |

The snapshot repaints the contents: OSC 10 and 11, the 256 OSC 4 palette entries, then the rows with their attributes (`\e[0;1;31mred bold\e[0m \e[0;38;2;0;200;0mtruecolor\e[0m wide:日本 emoji:👍 combining:é`). No change to SwiftTerm was needed.

For later steps:

- **Building for Linux from a Mac** needs the swift.org toolchain at the same version as Xcode's (6.4.2 here), installed under `~/Library/Developer/Toolchains`: Xcode's own toolchain can't use the static Linux SDK.
- **`SWIFTTERM_EXCLUDE_APPLE=1` is required** when cross-compiling from macOS. The manifest runs on the host, where `os(Linux)` is false (`Package.swift` lines 14–22).
- **The output** is in `.build/out/Products/Release-staticlinux-x86_64/`, not `.build/x86_64-swift-linux-musl/release/`.
- **Size:** 58 MB stripped, mostly Foundation and ICU data. Acceptable for a file copied to a remote once per version (#62). Whether `FoundationEssentials` alone is enough is worth checking.
- **`Terminal.getEnvironmentVariables` doesn't pass `PATH`** (it's commented out). `hangar-session` has to build the shell's environment with Hangar's own function (#63), or the shell starts with no `PATH` (#59).
- **Since #101** `hangar-session` itself is built this way, for both CPUs, and its tests run on Linux (§12.8). The size is the same, and why is measured there.
- **Not covered:** an aarch64 Linux binary (the same SDK with `aarch64-swift-linux-musl`, not run); building natively on Linux (the sandbox has too little disk and memory for the toolchain, and cross-compiling from a Mac is the likely release path); long-running load, and a full-screen program such as Claude Code under the headless terminal, which the relay covers (#77, #78).

### 12.2 Questions: who answers (#77)

Found on 2026-12-02 with the relay in process, SwiftTerm at `6d86d9f`. A headless `Terminal` with default `TerminalOptions`, 100×33 cells, was given a window's facts (foreground `#a0b0c0`, background `#102030`, red `#cc0000`, cells of 16×36 pixels) and asked each question on its own through `RelayScreen`. The window's `TerminalView`, styled with the same colours, was fed the same bytes for comparison. `RelayScreenQuestionsTests` holds the table as a unit test, so a SwiftTerm update that changes an answer fails it, and `RelayedTerminalViewTests` asks the headless terminal and a view the same and compares.

"Looked at" says whether the splitter takes the sequence for a possible question (herdr-core's rule, §3.2: `CSI` ending in `c n p q t u`, `OSC` with a `?`, `DCS` starting `$q` or `+q`). `\e` is `ESC`, `\a` is `BEL`.

| Question | Bytes | Looked at | The headless terminal answers | The window gets it |
|----------|-------|-----------|-------------------------------|--------------------|
| DA1 | `\e[c` | yes | `\e[?65;4;1;2;6;21;22;17;28c` | no |
| DA2 | `\e[>c` | yes | `\e[>65;20;1c` | no |
| DA3 | `\e[=c` | yes | nothing | yes, and does not answer either |
| XTVERSION | `\e[>q` | yes | `\eP>\|SwiftTerm+6d86d9f71f35:\e\\` | no |
| Device status | `\e[5n` | yes | `\e[0n` | no |
| Cursor position | `\e[6n`, `\e[?6n` | yes | `\e[1;1R`, `\e[?1;1;1R` | no |
| Colour scheme | `\e[?996n` | yes | `\e[?997;1n` (dark) | no |
| Foreground | `\e]10;?\a` | yes | `\e]10;rgb:a0a0/b0b0/c0c0\e\\`, from the facts | no |
| Background | `\e]11;?\a` | yes | `\e]11;rgb:1010/2020/3030\e\\`, from the facts | no |
| Cursor colour | `\e]12;?\a` | yes | `\e]12;rgb:a0a0/b0b0/c0c0\e\\`: the colour a program set, else the foreground | no |
| Palette entry | `\e]4;1;?\a` | yes | `\e]4;1;rgb:cccc/0000/0000\e\\`, from the facts. Entries 16–255 are worked out from the 16 | no |
| Kitty keyboard flags | `\e[?u` | yes | `\e[?0u` | no |
| DECRQM | `\e[?2026$p`, `\e[?2004$p`, `\e[4$p` | yes | `\e[?2026;2$y`, `\e[?2004;2$y`, `\e[4;2$y`. An unknown mode: `\e[?9999;0$y` | no |
| Text area in pixels | `\e[14t` | yes | `\e[4;1188;1600t`, from the facts | no |
| Cell in pixels | `\e[16t` | yes | `\e[6;36;16t`, from the facts | no |
| Text area in cells | `\e[18t` | yes | `\e[8;33;100t` | no |
| Window title, icon title | `\e[21t`, `\e[20t` | yes | `\e]l\e\\`, `\e]L\e\\`: empty, on purpose | no |
| XTGETTCAP | `\eP+q544e\e\\` (`TN`) | yes | `\eP1+r544E=787465726D2D323536636F6C6F72\e\\`. `RGB`: `\eP1+r524742=38\e\\` | no |
| XTGETTCAP, unknown name | `\eP+q7a7a7a\e\\` | yes | nothing | yes, and does not answer either |
| DECRQSS | `\eP$qm\e\\` | yes | `\eP1$r0m\e\\`. Unknown: `\eP0$r\e\\` | no |
| Program status supported? | `\e]7501;?\a` | yes | `\e]7501;?\a`, ended as the question was, `BEL` or `ST` | no |
| Pointer shape | `\e]22;?\a` | yes | `\e]22;0\a` | no |
| Clipboard read | `\e]52;c;?\a` | yes | nothing: it has no clipboard | yes. By the source it answers with the clipboard's text: the view asks its delegate (`MacTerminalView.swift` 5078–5097), and `RelayedTerminalView` hands over the pasteboard's text as `LocalProcessTerminalView` does (`MacLocalTerminalView.swift` 447–452). **Not confirmed on screen:** the one run saw no answer, with a clipboard that was probably empty |
| Kitty graphics query | `\e_Gi=31,s=1,v=1,a=q,t=d,f=24;AAAA\e\\` | no | `\e_Gi=31;OK\e\\`, which is dropped | yes, and answers `\e_Gi=31;OK\e\\` |
| DECRQCRA | `\e[1;1;1;1;1;1*y` | no | `\eP1!~0020\e\\`, dropped | yes, and answers the same |
| DECID | `\eZ` | no | the DA1 answer, dropped | yes, and answers the same |
| Kitty clipboard | `\e]5522;type=read;Lg==\e\\` | no | `…status=ENOSYS`, dropped | yes, and answers the same |
| Size reports on | `\e[?2048h` | no | a report, `\e[48;…t`, dropped | yes, and sends its own report, also after each resize |
| Focus reports on | `\e[?1004h` | no | `\e[I`, dropped | yes, and says whether the window has the focus |

What follows from it:

- **Every question in #77's list is answered by the headless terminal**, except a clipboard read and a kitty graphics query. With the facts, each answer is byte for byte the window's: both are the same emulator.
- **An answer counts only for a question that was then kept from the window** (`RelayScreen`). Whatever else the headless terminal sends is dropped, because the window got the same bytes and sends the same. herdr-core sends everything its screen answers and filters out the size reports (`relay.rs` at `d214843`, `without_resize_reports`). With one emulator on both sides the stricter rule is safe, and it keeps to one answer where the splitter and the parser disagree, as for the last six rows. The cost: **those rows get no answer while no window is attached.** #78's Detach has to switch the rule to "send everything" for as long as a tab has no view.
- **Seen in the app:** a program that sent DA1, `OSC 11 ; ?`, `CSI 6n`, a kitty graphics query and `CSI ? 2048 h` in one write got five answers, each once, read with `cat -v`. Sent `\e[c\e]11;?\e[5n\e(B\e[6n`, where `ESC` cuts the `OSC` short, it got four, each once, but not in the order asked: the headless terminal's two (DA1, the cursor position) came before the window's two (the background, `\e[0n`). `\e[5` `CAN` `n` got one `\e[0n`, from the window.
- **Answers can change places.** The headless terminal answers on its own actor at once, and the window a hop to the main actor later. So wherever one of two questions goes on to the window, the later question can be answered first. The image case below is the one known to matter.
- **The image case is open.** A program asks a kitty graphics query and then DA1, and takes DA1 arriving first as "no images". The headless terminal answers DA1 at once, and the window's answer to the image comes a hop later. herdr-core holds DA1 back for up to 100 ms (§3.2). Not built here (#77 leaves it out).
- **The cursor colour is not a fact.** SwiftTerm's view never tells its terminal the colour it draws the cursor in, so the window answers `OSC 12 ; ?` with the foreground unless a program set a colour. The headless terminal reads what programs set, and gives the same answer untold.
- **The colour scheme is always "dark".** Hangar never calls `updateColorScheme`, with or without the relay. When it does, the scheme becomes a fact.
- **What the window tells the session side:** its colours (the foreground, the background and the 16 ANSI colours) and its size (columns, rows, and a cell in pixels). The colours are told **every time the view is styled**, not only when they differ: the window's terminal takes its colours back on each restyle, whatever a program had set with `OSC 11`, and the headless terminal has to do the same or it goes on answering with the program's colour. The size is told when it changes, and never touches the colours. SwiftTerm's view has no public way to say how large its cells are, other than `cellSizeInPixels(source:)` of the terminal delegate it also is (`MacTerminalView.swift` 4926), which Hangar calls with a terminal that only stands in for the asker. A public property in the fork would be cleaner.
- **The two sides are apart already.** The session side (`Hangar/Terminal/Relay/`: the pty, the splitter, the headless terminal, the inbox, the relay's actor) is `RelaySession`, which the side with the window knows through the `ShellRelaying` protocol it declares: start, write, resize, restyle, show, drop the status, give back, terminate, close, and one ordered stream of outputs. Close means that the window lets go, not that the shell ends: closing a tab is terminate and then close, and from #57 on quitting is close alone. A shell that could not be started comes out with the system's reason, and the window's side words the message. It imports no AppKit and uses no type of the app. The side with the window (`RelayedShell`, `RelayedTerminalView`) knows it only through that protocol, and the tab's session knows a shell only as `TabShell`, which hands out process ids as a value and no pty. For #59 the calls become messages and the stream becomes what the process sends back. Still read in process: the shell's process ids and its foreground group, for `ProcessInspector`.
- **Flow control is credit already.** Each output of the shell says how many bytes were read for it, and the window gives that number back once it has shown them. The thread that reads the pty waits while a megabyte was not given back. Seen in the app, in a debug build in the VM: three million lines of `seq` took 19 s with the relay and 7.4 s without, and the last line arrived in both. The relay reads everything twice, and the window's terminal reads on the main actor, which SwiftTerm's own view does not.
- **A question is asked only where the terminal is between sequences.** Each question is fed to the headless terminal alone, and kept from the window when it was answered. After a sequence that `ESC` cut short, the next sequence is what takes a terminal out of the first: SwiftTerm still reads an `OSC` that `ESC` ends (`EscapeSequenceParser.swift` 1646–1672), so `\e]11;?` followed by `\e[c` gets two answers. A window that was not given the `\e[c` would stay inside the `OSC`, swallow what follows, and answer too in the end. So after a sequence that was cut short, or handed on unexamined (longer than 64 bytes for a `CSI` or 512 for a string, or an `APC`, `PM` or `SOS`, which are not followed), the next sequence goes on to the window whatever it is, and the window answers. herdr-core's `judge()` does not make this difference.
- **What ends a sequence in SwiftTerm** (`EscapeSequenceParser.swift` 340–470; `SwiftTermParserTests` asks a terminal): `SUB` cancels any sequence. `CAN` cancels an `OSC` or an `APC` and nothing else: in a `CSI` it is carried out as a control character and the sequence goes on, so `\e[5` `CAN` `n` is answered. The splitter hands on a `CSI` with any control character in it as it is, for the window to answer: kept from the window with the answered question, a line feed in it would be lost. `0x9C`, `ST` as one byte, ends an `OSC` or a `DCS`, unless it is the middle byte of a character in an `OSC` (`✓` is `E2 9C 93`), so a string with that byte in it is handed on at once. **For #78:** the first paint cannot rely on `CAN` to bring the window's parser to ground (§5.1). `SUB` does, from every state.
- **The window gets `ST` where a question was answered.** `ESC \` does nothing outside a string (`EscapeSequenceParser.swift` 791). Without it, the text before and the text after the question reach the window's terminal as one run, and SwiftTerm does not read one run as it reads two: half a character on each side becomes a whole one, and a `DEL` takes a cell or none depending on what else is in its run.
- **A test compares the relay with one terminal** (`RelayDifferentialTests`): streams made at random of the bytes sequences are made of, cut at random places, go through the relay, and a terminal that reads what the relay hands on has to end up where a terminal that read the whole stream is, with the same answers given. It holds for 12 000 runs. It found the two points above, and three places where SwiftTerm reads the same bytes differently depending on where a read ends, relay or not: after `ESC c`, the rest of the same read is read another way (`EscapeSequenceParser.swift` 1697); a byte from 0x80 on that is no part of a character; and `DEL`. The test leaves those out.
- **Not covered:** an `OSC` that asks and sets in one sequence (`\e]10;?;#000000\a`), which is kept from the window whole, with its setting.
- **8-bit controls are no questions.** Between sequences SwiftTerm prints `0x9B` as text and does not take it for `CSI`, so `0x9B c` gets no answer from either terminal, with or without the relay. Inside a sequence an 8-bit control does start or end one, and the splitter hands such a sequence on as it is.

### 12.3 The first paint (#78)

Found on 2026-12-03 with Reattach and Detach built in process, SwiftTerm at `6d86d9f`. A tab on the relay can lose its window's terminal and get a fresh one, painted from the headless terminal: what attaching after a quit will do (step 3), tried inside one launch. `RelayPainter` builds the paint, `RelayPaintTests` holds one test for each part of it, and two more suites compare terminals after a paint (below). `\e` is `ESC`, `\a` is `BEL`.

**The paint, in the order a terminal reads it:**

1. `SUB`, `\e\\`. The headless terminal is given the same three bytes first, so both parsers are between sequences at the same place in the output.
2. The normal buffer, scrollback and screen: `contentSnapshot(region: .all, buffer: .normal)`, rebuilt without its colours, as `ansiRepresentation()`.
3. With a full-screen program: `CUP` to the normal buffer's cursor, `\e[?1049h` (which saves that cursor, as a program that enters does), `\e[H`, and the alternate buffer the same way.
4. The colours: `OSC 10`, `OSC 11`, the 256 entries of `OSC 4`, and `OSC 12` when a program set a cursor colour.
5. The saved cursor of the screen that is shown, when one was saved: `CUP`, its pen, `\e7`.
6. The margins of that screen: `\e[t;br`, and `\e[?69h` with `\e[l;rs`.
7. The cursor: `CUP`, the last cell again when the cursor waits to wrap, and the pen.
8. The modes that differ from a new terminal's, the kitty keyboard flags (`\e[>flags u`) and the cursor's shape (`\e[n q`).
9. `OSC 2` with the title, `OSC 7` with the shell's directory, and one `OSC 7501` for each status record, oldest first.

**Why in this order:**

- **The rows come first** because `ansiRepresentation()` writes them for a terminal that wraps, has no margins, and neither inserts nor counts from a margin.
- **The colours come after the rows**, where `ansiRepresentation()` would put them first. They are written by the painter, in the same form, because of the next point.
- **A paint can have two steps, each with a size.** SwiftTerm leaves the normal buffer at its old size while a full-screen program has the terminal, and resizes it when the program leaves (`Terminal.swift` 1399–1414, 1449–1458). `ansiRepresentation()` writes rows for a terminal of the buffer's own width, so after a resize under `vim` the screen behind it cannot be painted into a terminal of the new size: its wrapped lines come out on top of each other. The paint then has a step at the old size, with the normal buffer, and one at the new size, with the rest. SwiftTerm's view resets its terminal when it is given a size (`AppleTerminalView.swift` 5410), colours included, so everything but the rows is in the last step.
- **The cursor comes before the modes.** With origin mode a place counts from the margins and cannot be outside them, but the cursor can be: SwiftTerm does not move it when the mode is set (`Terminal.swift` 7387–7389), and a line feed takes it out of the region. Placed first, with rows counting from the top, it stays. `DECSTBM` does move the cursor, so the margins come before it.
- **A mode is set only where it differs from a terminal that was just made**, which is asked the same once. An explicit `\e[?12l` would take the person's cursor blink away, and `\e[?1000l` after `\e[?1002h` turns the mouse off again. The same holds for the cursor's shape.

**What the paint carries, and what it loses.** "Read from" is the public API at `6d86d9f`.

| State | Read from | In the paint | A fork patch would need |
|-------|-----------|--------------|--------------------------|
| Scrollback and screen: text, colours, styles, wide characters, wrapped lines | `contentSnapshot` of `.normal`, `ansiRepresentation()` | yes | |
| The screen of a full-screen program | `contentSnapshot` of `.alt` | yes | |
| Which screen is shown | `inputState.isAlternateBuffer` | yes | |
| The old size of the screen behind a full-screen program | the snapshot's `dimensions` | yes, as a step of its own. The painted terminal brings that screen to the new size at once, and the headless one when the program leaves, so the cursor behind the program can come back in another column in the two: SwiftTerm does not move a saved column with the lines | |
| Default colours and the palette, as programs set them | the snapshot's `foregroundColor`, `backgroundColor`, `palette` | yes | |
| The cursor's colour | `Terminal.cursorColor` | yes, when a program set one | |
| The cursor's place | `buffer.x`, `buffer.y` | yes | |
| A cursor that waits to wrap | nothing: `Buffer.pendingWrap` is internal (`Buffer.swift` 385), and the column is the last one either way | guessed: in the last column on a cell that was written, the cell is written again. **Wrong for a cursor that was moved there** onto text and does not wait, as in `vim` on a line as wide as the window: the painted terminal then waits, and a character printed next, without a cursor move first, starts the next row there and replaces the last cell in the headless terminal. A test keeps this in sight. A narrow cell that would come out wide when written again (a heart with `U+FE0F`, a wide character made narrow with `U+FE0E`) is not written again, and its cursor does not wait. Neither is a wide character that the last column cuts in two, which a full-screen program's screen keeps after the window got narrower | the flag, public |
| The pen | `currentAttribute` | yes, but for the protection of `DECSCA` | |
| The saved cursor of the screen that is shown: place and pen | `buffer.savedX`, `savedY`, `savedAttr` | yes | |
| What else `DECSC` saves: origin mode, character set, protection, the wrap that waits | nothing | no | the four fields, public |
| The saved cursor of the screen that is not shown | nothing: only the active buffer is public | the place, when the program entered with 1049: it is that buffer's cursor. The pen, no | both buffers, public |
| Scroll region and left and right margins of the screen that is shown | `buffer.scrollTop`, `scrollBottom`, `marginLeft`, `marginRight` | yes | |
| The margins of the screen that is not shown | nothing | no | both buffers, public |
| Modes 1, 5, 6, 7, 9, 12, 25, 45, 66, 67, 69, 95, 1000, 1002, 1003, 1004, 1005, 1006, 1007, 1015, 1016, 1045, 2004, 2031, 2033, 2048, and ANSI 4 and 20 | DECRQM, asked of the headless terminal | yes, where they differ from a new terminal | |
| The modes of a program that set the level to VT100 or VT200 | DECRQM is not answered then (`Terminal.swift` 6281–6284) | no. From the source, not run | the modes as a value |
| Mode 2026, synchronized output | DECRQM | left out: a fresh terminal would show nothing until the program ends its frame. A paint taken inside a frame shows half of it until the next | |
| Mode 5522, kitty paste events | not asked | no | |
| The kitty keyboard flags in force on the screen that is shown | `\e[?u` | yes, pushed once, so a program's pop leaves none | |
| The flags a program pushed below those, and the flags of the screen that is not shown | nothing: the stacks are private (`Terminal.swift` 662–673) | no | the two stacks |
| The cursor's shape | DECRQSS ` q` | yes, when it differs from a new terminal's. A program that set the very default is taken not to have set one | |
| The title | the terminal's delegate | yes | |
| The stack of titles, `\e[22t` and `\e[23t` | nothing | no. `vim` puts the title back when it ends, and a terminal painted after it saved one has none to put back. The app takes titles from the headless terminal, so nothing shows | |
| The shell's directory, `OSC 7` | `hostCurrentDirectory` | yes | |
| What programs report, `OSC 7501` | `programStatusRecords` | yes | |
| Character sets (`\e(0`) and the shift between them | nothing | no | `charset` and the four sets |
| Tab stops | nothing | no | `tabStops` |
| Images (kitty, sixel, iTerm), `OSC 8` links | not in a content snapshot | no | a snapshot with them |
| The marks of `OSC 133`, pointer shapes (`OSC 22`), progress (`OSC 9;4`) | nothing | no | |
| The view's own: where it is scrolled to, the selection, a search | the view | no. The find bar closes | |
| A sequence the shell is in the middle of printing | nothing: SwiftTerm does not hand out a half sequence, as herdr-core's emulator does | cut short on both sides. A sequence the splitter still holds back was read by neither terminal, and goes on whole. Not built: holding the attach back until the splitter is between sequences, which would cut nothing | the parser's pending bytes |
| A character whose bytes two reads share | nothing | dropped on both sides, by the `\e` | |
| A character that joins the one before the paint: a skin tone, or a joiner and what follows it | nothing | it joins in the headless terminal and stands alone in the painted one, so the two differ in that cell. A combining accent and a variation selector come out the same in both | a way to tell a terminal that its last character goes on |

**What was measured:**

- **Streams made at random** (`RelayPaintDifferentialTests`): 250 parts each, of text, wide characters, long lines, the pen in 16, 256 and true colours, cursor moves, erasing, inserting and deleting, the scroll region, origin mode, modes, the cursor's shape, colours, title, directory, status reports, the alternate screen, the kitty keyboard flags and the saved cursor. Each is cut at a random part. One terminal reads the first half and is painted into a fresh one, both read the second half, and both have to end where a terminal is that read everything and was never painted: the same rows on both screens, cursor, input state, colours, title, directory and status, and the same answers to DECRQM for every mode, DECRQSS for `r`, `s`, `m` and ` q`, `\e[?u` and `\e[6n`. It holds for the 150 streams the suite keeps, and held for 300 while it was written.
- **What it found**, each now either in the paint or kept out of the streams with a comment: the pen that `\e[?1049h` saves with the cursor behind a full-screen program; the kitty flags of the screen that is not shown; the origin mode a cursor was saved with; and a cursor outside the margins with origin mode set, which is why the cursor is placed before the modes.
- **Four real programs** (`RelayPaintRecordedTests`, `RecordedStreams`): what zsh with a coloured prompt, `less`, `vim -u NONE -N` and Claude Code 2.1.309 on its first screen printed, recorded on a pty of 80 by 24 cells, goes through a `RelayScreen`. At 47 places spread evenly over each recording, also inside sequences and characters, a fresh terminal is painted. It is where the headless terminal is right after the paint, by all of the above, and still after both read on to the next place. The one difference is `vim`'s title stack, as in the table.
- **In the app**, in the VM, a debug build: at a prompt after a coloured listing the log said the repaint matched (7.5 KB, read by the view in 2 ms). With a full scrollback of 528 coloured lines of 90 characters it matched too (61 KB, 4 ms). The 256 palette entries are 6.8 KB of every paint. `less`, `vim` and Claude Code in the app are the manual cases X-50 to X-52.
- **The in-app check** is a fingerprint, `ScreenFingerprint`: FNV-1a hashes of each screen's `ansiRepresentation()`, the cursor, the colours and the `TerminalInputStateSnapshot`, taken of the headless terminal when the paint is built and of the view right after it read the paint. A view's terminal is not public, so this is all of it that can be compared there. The log says "The repaint matches the headless terminal", or what differs.

**What else follows from it:**

- **The paint is built between two inputs of the relay's actor.** An attach is one input and the paint one output, so the paint covers every input before it and none after, without a lock (§5.1). The window's side changes its view where the paint comes in the stream, not when the person asks: until then the old view is fed, and it has shown everything the paint covers.
- **A view answers a hop to the main queue after it is fed**, and only if it is still there by then (`AppleTerminalView.swift` 2139–2155, `MacTerminalView.swift` 1644–1650). So the view that goes is kept for one more turn of the main queue with its way to the shell, for the answers that are still on their way, and is then cut off from the shell for good.
- **Two sequences in the paint make the fresh view send at once:** `\e[?1004h` and `\e[?2048h`. Seen in the app with `cat -v`: at a Reattach a program that had both turned on got `\e[O`, one size report with the size it knew, and `\e[I`. The `\e[O` is the fresh view's, which has no keyboard while it is painted.
- **A view that is closed says nothing about the focus** (`MacTerminalView.swift` 1028–1029), and it is closed before it gives up the keyboard. So at a Detach nobody told a program that listens. The headless terminal's own report, which was dropped, now goes to the shell.
- **Every attach asks for a paint of its own, and the view takes over with the last.** With one paint for several attaches, Reattach, Detach, Reattach ended without a view: the one paint came before the place of the Detach. And a fresh view's colours, told after the paint was asked for, were not in it. The session side counts a window as there from the first attach on, though. So when a tab without a view is reattached twice before the first paint is read, the headless terminal leaves the questions only a window answers (the last six rows of §12.2's table) to a window that is not there yet, for the milliseconds until the second paint is read. No output is lost: it is in that paint.
- **AppKit tells a view that its appearance changed when it lands in a window**, also when the window looks as the view did. `RelayedTerminalView` restyled itself then, and told the session the colours, which takes back what a program set: a background set with `OSC 11` was in the paint and gone a moment later. It now restyles only under another appearance. Seen in the app: the colour stays, and `OSC 11 ; ?` answers it.
- **While a tab has no window's terminal, the headless terminal sends every answer it makes** (`RelayScreen.hasWindow`), which covers the last six rows of §12.2's table, and counts as not looked at, so a program that turns focus reports on is told `\e[O`. What the app shows itself is still never answered.
- **Title, status and whether a full-screen program has the terminal are told by the session side**, attached or not, after the input they came from (`RelayOutput`), as herdr-core's holder does (`viewers.rs` 180–234 at `d214843`). The view reads the same bytes and reports nothing. Several titles in one read give one report, the last.
- **For the protocol (#58):** an app that starts fresh knows nothing of a session, so a paint brings the title, the status records and the full-screen flag with it, as values (`RelayPaint`). They are not sent again as changes, or a window that attaches would hear every finished program finish once more. A paint is a list of steps, each a size and bytes, because of the resize under a full-screen program. SwiftTerm's status record has no public initialiser, so the session side tells the status in a value of its own (`RelayProgramStatus`: the id, the state and the program's name), and nothing in `RelayOutput` is SwiftTerm's any more. `WindowColors` still carries SwiftTerm's `Color`. An app that starts fresh (#57) has to put the paint's title and status into the window's state as values too, without the attention a change brings: in process the state has them already, and only the shell's own copies are set from the paint.
- **A fork patch would shrink the table.** Most of what is lost is state SwiftTerm has and does not hand out: the wrap that waits, both buffers with their margins and saved cursors, the kitty stacks, the character sets, the tab stops. A snapshot that carries them, and a way to restore one, would replace the paint's guesses (#76 touches the same fork).

### 12.4 The session protocol as built (#58)

Built on 2026-12-03, SwiftTerm at `6d86d9f`, herdr-core read at `d214843`. A tab with `experimental-relay` now does everything through the protocol. `RelayedShell` holds a `SessionClient`, which makes a frame of each call. `SessionServer` reads the frames and calls `RelaySession`, and writes what the session side has for the window. Both ends ran inside the app when this was built, with a pipe in memory between them (`MemoryPipeEnd`). #59 put a process's standard input and output in the pipe's place (§12.5): the wire is the same, and the pipe in memory is for tests. Tabs without the setting are untouched: their view runs the shell itself.

**Where the code is.** The session's end is in `Hangar/Terminal/Relay/Wire/`: frames, messages, the transport, the pipe, the server. Its own files import Foundation and SwiftTerm, and neither Darwin nor `os`. When this was written the folder did not build for Linux all the same: the values it writes into messages, `TerminalSize` and `ShellProcesses`, are in `Relay/` and imported Darwin, for `winsize` and `pid_t`, as `ShellPty` and `ShellPipe` did. Since #101 all of `Relay/` imports Foundation in Darwin's place and builds for Linux (§12.8). The window's end is `SessionClient` and `SessionClientListener` in `Hangar/Terminal/`.

**Frames.** Every frame is `[channel u32 LE][kind u8][length u32 LE][payload]`, as herdr-core's (`wire.rs` 33–50, `schema/README.md`).

- **A payload is at most 16 MiB.** A frame that announces more is refused when its header is whole, before its payload is kept.
- **A sender splits data above 1 MiB** into several frames. An empty data frame is sent as one, and means something on channel 1 (below).
- **One queue per direction.** Frames are written in the order things happened and handled in the order they are read. A channel says what a frame is. It does not reorder, unlike herdr-core, where channel 0 goes first.
- **A frame of an unknown kind or channel, and a message of an unknown `type`, is skipped.** That is how a newer peer says something new.
- **Kinds 3 to 6 of herdr-core are not used** (`RESIZE`, `FOCUS`, `FACTS`, `AUTOMATIC_INPUT`). The size and the colours go as messages, because a size here carries the cell's pixels and both are rare. The focus is not told: the window's terminal reports it to the program itself, as bytes. Kind 6 is kept for #76.

| Channel | Kind | Direction | Payload |
|---|---|---|---|
| 0 | 0 `DATA` | both | one JSON message |
| 0 | 2 `CLOSE` | window → session | empty: the window lets go (`close`) |
| 0 | 2 `CLOSE` | session → window | `{"message":"…","reason":"version"}`, or `"protocol"`, `"replaced"`, `"terminated"` (the last two since #57, §12.6): the session ends the connection |
| 1 | 0 `DATA` | window → session | `write`: bytes for the shell |
| 1 | 0 `DATA` | session → window | bytes for the window's terminal (`shellPrinted`). Empty when there is nothing to show, as while the tab is detached: the shell printed all the same |
| 1 | 1 `CREDIT` | window → session | `u32 LE`: how many bytes of channel 1 `DATA` the window has shown |
| 2 | 0 `DATA` | session → window | the bytes of a paint's steps, one step after the other. The next `painted` message says how they divide |
| 3 | 0 `DATA` | window → session | `show`: the app's own text |
| 3 | 0 `DATA` | session → window | the same bytes (`appPrinted`), in order with what the shell printed |

`ESC \` in place of an answered question (§12.2) is ordinary data on channel 1.

**Messages.** One JSON object per frame on channel 0: a `type`, and at most one more field with what that type carries. Every name is written out in the code (`CodingKeys`), in snake case, so renaming a Swift property cannot change the wire. Keys are sorted, a slash is not escaped, and a value that is absent is left out, never `null`. Typing, output and credit are never JSON: a message goes per title, status, process change and resize.

From the window (`WindowMessage`, `WindowRequest`):

```json
{"hello":{"emulator":"SwiftTerm+6d86d9f71f35:","features":["paint-1"],"min_version":1,"version":1},"type":"hello"}
{"start":{"directory":"/Users/me","environment":["TERM=xterm-256color","LANG=en_US.UTF-8"],"executable":"/bin/zsh","name":"-zsh"},"type":"start"}
{"size":{"cell_height":36,"cell_width":16,"cols":120,"rows":40},"type":"resize"}
{"colors":{"background":{"blue":12336,"green":8224,"red":4112},"foreground":{"blue":49344,"green":45232,"red":41120},"palette":[{"blue":0,"green":0,"red":52428}, … 16 in all]},"type":"restyle"}
{"colors":{"background":{"blue":12336,"green":8224,"red":4112},"foreground":{"blue":49344,"green":45232,"red":41120},"palette":[{"blue":0,"green":0,"red":52428}, … 16 in all]},"if_changed":true,"type":"restyle"}
{"type":"attach"}
{"type":"detach"}
{"type":"clear_program_status"}
{"type":"terminate"}
```

From the session (`SessionMessage`, `SessionEvent`), each a `RelayOutput`:

```json
{"hello":{"emulator":"SwiftTerm+6d86d9f71f35:","features":["paint-1"],"min_version":1,"version":1},"type":"hello"}
{"processes":{"foreground":4400,"shell":4321},"type":"processes"}
{"type":"processes"}
{"reason":"forkFailed(35)","type":"failed_to_start"}
{"code":0,"type":"exited"}
{"type":"exited"}
{"paint":{"alternate_screen":false,"fingerprint":{"colors":"123456789abcdef0","cursor":"000000000000002a","modes":"ffffffffffffffff","screen":"8f3a1c0277e45b19"},"program_status":[{"app":"claude","id":"","state":"working"}],"steps":[{"bytes":5,"cols":120,"rows":40}],"title":"~/work","uncompared":[]},"type":"painted"}
{"type":"detached"}
{"title":"~/work","type":"title"}
{"program_status":[{"app":"claude","id":"","state":"blocked"},{"id":"task/1","state":"done"}],"type":"program_status"}
{"program_status":[],"type":"program_status"}
{"active":true,"type":"alternate_screen"}
```

- **`processes` without a body** means that no shell runs. **`exited` without a `code`** means that a signal ended the shell.
- **A colour is 16 bits a part** (`WindowColor`), which is what a terminal answers a program with. `WindowColors` no longer holds SwiftTerm's `Color`, so nothing that goes into the session side or comes out of it is a SwiftTerm type.
- **A fingerprint's numbers are 16 hexadecimal digits each**, as text, so that no reader of JSON has to hold 64 bits in a number. `alternate_screen` is there while a full-screen program has the terminal. The parts in `uncompared` have the same names. A name the reader does not know is left out.
- **What a newer peer may say is read, not refused.** A field that is not known is skipped. A status record whose `state` is not one of `idle`, `working`, `done`, `blocked`, `error` is left out, and the rest of the message is read (`WireProgramStatus`). A fingerprint that cannot be read counts as absent, so the paint is not compared. A `hello` needs only `version` and `min_version`: without `features` it has none, and without `emulator` it is equal to no emulator.
- **Every name that tells messages apart is written out in the code**, as the raw value of its case: the types of both directions, the states, the parts of a fingerprint. Renaming a case cannot change the wire.
- **Numbers are checked where a message is read**, before they are used (`WireLimits`). A terminal has 1 to 4096 columns and rows, in a `resize` and in a paint's step: a size becomes a terminal's buffers, and a wrong one allocated until the app died. A cell is 0 to 4096 pixels. A palette has exactly 16 colours, because SwiftTerm leaves any other count out without a word. A paint's step takes no fewer bytes than none and no more than are left. A number out of bounds is a message that cannot be read, and ends the connection.
- **`WireExamplesTests` holds every line above**, reads it as the value it stands for, and writes that value back to the same bytes. So this section, the reader and the writer cannot drift apart unnoticed. Only the palette is cut short here.

**The paint.** The session sends the bytes of all steps on channel 2, in frames of at most 1 MiB, and then `painted`, whose `steps` say how many bytes each takes. The window collects channel 2 until the message comes. The steps have to take exactly the bytes that came, no other frame may come between the bytes and the message, and the bytes of one paint may not pass 256 MiB. Otherwise the connection ends.

**Hello.** Each side sends `hello` as its first frame, without waiting for the other's, and the first frame read has to be one.

- **Version.** The two speak `min(a.version, b.version)`, if that is at least `max(a.min_version, b.min_version)`. Both are 1 now. The rule lets a newer app serve an older session, which #57 needs.
- **No version in common.** The session sends `CLOSE` with `"reason":"version"` and has carried out nothing. The client ends, and the tab shows one line, "This tab's session speaks another version of Hangar's session protocol." The line is worded on the window's side and fed to the view directly (`SessionLoss`, §12.5): what the app shows otherwise goes through the session.
- **Features** are names, used only when both sides list them. There are none yet, and nothing fails over one.
- **The emulator** is what SwiftTerm answers to XTVERSION (`EmulatorIdentity`): a headless `Terminal` is asked once, because `SwiftTermBuildInfo` is not public. When the two differ, the client drops a paint's fingerprint, and the log says "was not compared" in place of "matches". The fingerprint is made of what `ansiRepresentation()` writes, which is only the same between equal builds.

**Credit counts the bytes the window received.**

- The window sends `CREDIT` for the payload of each channel 1 `DATA` frame it has shown. The client hands `RelayedShell` each output with the count of its own bytes, so `RelayedShell` is as it was.
- The session side counts what the shell printed (`read`), which can be more: a question that was answered travels as two bytes, and nothing travels while the tab is detached. The server gives back the difference itself, at once (`SessionServer.forward`). So output that never travels never waits for a window, which is #57's "no credit while no window is attached".
- The bound is the inbox's 1 MiB, as before. The window does not need to know the number.
- The server keeps `unshown`, what it sent minus what was credited. A `CREDIT` above it is cut down to it. A `CREDIT` whose payload is not four bytes ends the connection.
- **Why not herdr-core's `read` on the wire:** `DATA` stays plain bytes, both ends count the same thing by themselves, and when a connection is lost `unshown` is exactly what the session has to give back for the window that never will (#57).

**The shell's processes.** The window no longer asks the pty. The relay looks at the shell's process and its foreground group (`ShellProcesses`) when the shell started, with each read, and when it ended, and tells a change as `processes`, before the output it noticed it with. So `exited` comes after the `processes` that says no shell runs. Between two outputs, what the window knows can be out of date, by as much as the next point says.

- **The start is an input of its own** (`RelayInput.shellStarted`), because a shell that starts silently would otherwise count as not running until it prints.
- **The relay also looks by itself** (`RelayInput.lookAtShell`, `TerminalRelay+Processes.swift`): 0.1 s after the shell last started or printed, then after gaps that double (0.2, 0.4, 0.8, 1.6, 3.2 s), and every 6.4 s from then on while a shell runs. News of the shell starts the gaps over, whenever it comes: one task waits for the next look, and news that comes while it waits for one further off than 0.1 s replaces it with a task that waits that long. While the shell prints without a pause, nothing is replaced. A look is one question to the pty, and tells the window only what changed.
- **Why news is not enough.** A shell echoes the Return that enters a command before it starts the program, so with that read the shell still has the terminal. The second program of `sleep 1; sleep 100` starts a second later and prints nothing. And right after the start the shell's process may not have its pty yet. With only the one look 100 ms after the last read, which was built first, the window went on naming a program that was gone, or a shell at a prompt it no longer had.
- **What is still late.** A program that starts or ends without printing is noticed within about as long again as the shell had been quiet before it, and within 6.4 s at most. Until then `processes` names what was there before. So the three places that decide on it can decide on something old: the alert that names what a tab runs, ⌘K's question whether a program runs, and the resume command, which is typed only when the shell has the terminal (`TerminalSession.isShellAtPrompt`). The resume command is entered right after the shell's first prompt, which is a read, so there the value is fresh. Deciding these where the shell is, as requests, would take the gap away (below).
- **The client keeps the last value** and answers `isRunning` and `processes` from it.
- **The pty is asked through a descriptor of the relay's own**, duplicated for the one question and closed after it (`LocalProcess.duplicatePrimaryDescriptor()`). The process's own descriptor is only a number once the shell ended, and the relay asks with every read, also then. A tab whose view runs its shell asks as before.
- **While the last of a shell's output is read after its end**, the pid is 0 and the group -1, and `processes` says so before it says that no shell runs (`LocalProcess.swift` 428–435, 533–539). That was so before the protocol.

**What ends a connection.**

| What happens | The session's end | The window's end |
|---|---|---|
| A frame above 16 MiB, JSON that cannot be read, a known `type` without its body, a number out of bounds, something before `hello`, a second `hello`, a paint that does not add up, a `CREDIT` that is not four bytes | sends `CLOSE` with `"reason":"protocol"` and what was wrong, then as a lost connection | logs it, sends an empty `CLOSE`, ends `outputs` |
| The stream ends, also in the middle of a frame | lets go of the session (`SessionServer.connectionEnded`), which ends a shell that still runs, as letting go of `RelaySession` always did | ends `outputs`, the shell counts as not running, and logs it. Since #59 this is a loss unless the window had let go, inside a frame or not (§12.5) |
| `CLOSE` from the other end | as a lost connection | logs the reason, ends `outputs`. Since #59 a loss, which the tab says (§12.5) |

Each end sees the end of a connection in one place: `SessionServer.connectionEnded()` and `SessionClientListener.run()`. The `CLOSE` a session sends is the last frame it sends: what the session side still has for the window by then is not sent after it. When the shell ends, the server keeps serving: the app's message that the shell ended is shown through the session.

**The transport** (`WireTransport`) hands bytes to the other end without waiting, so the client calls it from the main actor, and gives what arrives as a stream. One over a file descriptor (#59, #57) queues and writes from a task of its own. The pipe in memory holds what is on its way without a bound, because a stream that is bounded drops what does not fit. The protocol bounds it: output by credit, a paint by being one per attach. Typing and pasting were not bounded before either (`LocalProcess.send`).

**Where it runs.** The client's calls and `RelayedShell`'s loop are on the main actor, one hop per output as before. Decoding is off it, in `SessionClientListener`. `SessionServer` and `TerminalRelay` are actors too. `LocalProcess.startProcess` now runs on the server's actor and not on the main thread. SwiftTerm's reading thread still waits at `RelayInbox` and nowhere else. A `CREDIT` always reaches the inbox, because the server's actor never blocks.

**Tested without a shell.** Each end is tested against a hand-written peer on the pipe, and both together with the real session side: the cases of `RelaySessionTests` through client, pipe and server, also over pipes that cut everything into pieces of one and of seven bytes (`SessionProtocolTests`). A test plays the shell: the session side runs its shell behind a small protocol (`ShellRunning`), and a test hands it one that starts nothing and records what it is told (`FakeShell`), puts into the session's inbox what a shell would print, and says what the shell's processes are. So the tests check that the size, the start, what is typed, the end and the headless terminal's answers reach the shell, through the server and through the whole protocol. A real shell on a pty (`PtyShell`) is only started in the app.

**Seen in the app**, in the VM, one short try each, with `experimental-relay = true`:

- **Throughput, release builds.** `sh -c 'seq -f %.0f 1 3000000'` in a window of 900 by 450 points took 4.17 s and 4.09 s with the protocol, and 4.43 s and 3.97 s in a release build of `504e0bb`, where the window called the session side directly. The three more hops each way and the two more copies of each read do not show.
- **The main thread.** Sampled for four seconds while `yes` printed, release build: of 1722 samples of the main thread, 1450 were the view reading its bytes and 2 were the client sending credit. Off it, the headless terminal's reading took nearly all of the cooperative threads' time, and the server, the listener and the frames about a hundredth. No JSON showed.
- **The emulator's identity** in the app's build is `SwiftTerm+6d86d9f71f35:`, with the commit, as the log's "speaks protocol 1" line has it for each tab.
- **`startProcess` off the main thread:** every tab came up with its prompt, seven at once.
- **A Reattach** read its paint through the protocol and matched: 7175 bytes in 2 ms at a prompt, 39 030 bytes in 3 ms with a full scrollback, as before the protocol (§12.3).
- **Teardown.** Five tabs opened and closed left the shell count where it was, with one "ended" line in the log for each. ⌘W on a tab that ran `sleep 300` named `sleep`, which prints nothing, and "Close" left neither the shell nor the `sleep`.
- **A silent program.** After `sh -c 'printf "\e]7501;state=blocked:app=test\a"; kill -9 $$'; sleep 25` the orange dot stayed through the `sleep`, also after two Returns, and went with a Return at the prompt.
- **A command entered at a prompt that sat idle.** The line of the try before, with `sleep 12`, was typed and left for ten seconds before Return, so that the relay was waiting for a look seconds off. Three seconds after Return the orange dot was still there, and it went with a Return at the prompt. The first version of the looks that go on did not wake for the echo, and would have noticed the `sleep` up to 6.4 s late, after the Return had already dropped the status.
- **A program that starts later, silently**, tried after the relay was made to go on looking: two seconds after `sleep 1; cat` was entered, ⌘W named `cat`, and after `sleep 1; sleep 100` it named `sleep`, the second one, and "Close" left neither. Before, only a look 100 ms after the last output followed, and the first `sleep` would have stayed what the window knew.

**Left out, and where it goes in:**

- **What an attach brings beside the paint** (#57): whether the shell has ended and with what code, its processes, and the colours the session was last styled with. They fit into `painted` as fields of `paint` that may be absent. A reader skips fields it does not know.
- **A lost connection** (#57) is more than one changed place. Today a server is made for one connection and holds the session for as long as that lasts, and a client has one transport for its whole life. For a session that outlives its window:
  - **A server per session, serving one connection after another**: `run()` becomes something like `serve(_ transport:)`, called again for the next window. The session is then held by whatever keeps sessions, not by a connection.
  - **What is kept per connection starts anew together.** It is one value already, `SessionServer.Connection`: the frame reader, whether the window said `hello`, `unshown`, and whether the connection is over. A new connection gets a new one.
  - **The forwarder outlives a connection.** It is a child of `run()` now and ends with the session's outputs. It has to go on taking outputs while no window is there, and give back all of `read` for them, as it does for a detached tab, or the shell stops after a megabyte.
  - **At the end of a connection** (`connectionEnded()`): detach, and give back `unshown` for the window that never will, in place of `session.close()`.
  - **On the window's side** the client gets a new transport while `outputs` stays the same stream, which `RelayedShell` reads for the tab's whole life. Today `SessionClientListener.run()` ends `outputs` when its transport ends. That end is where the tab is dimmed and attaches again.
- **A window far behind gets a paint instead of the backlog** (#57). The server knows how far behind the window is (`unshown`), and the inbox how much waits.
- **The answers of the window's terminal** (#76) travel as ordinary `DATA` on channel 1. Kind 6 on channel 1 is kept for them.
- **`clear` and "forget the program that is gone"** decide on the window's side from values a round trip old (`TerminalSession.clear`, `forgetProgramThatIsGone`). They would be requests, decided where the headless terminal is.
- **Modes between unequal emulators.** A paint sets the modes that differ from a new terminal's, which is only right when both ends are the same SwiftTerm. `hello` says when they are not. Then only the fingerprint is dropped so far, and the paint is read as it is.
- **Several windows on one session**, and a status record with more than three fields.

### 12.5 The session process as built (#59)

Built on 2026-12-03, SwiftTerm at `6d86d9f`. A tab with `experimental-relay` now has its shell in a process of its own: the app starts one `hangar-session` per such tab and speaks the protocol of §12.4 to it over the process's standard input and output. The wire did not change. A session still ends with its window: outliving the app is #57. Tabs without the setting are untouched, and start no process.

**Since #57 (§12.6)** this section is the step before. `hangar-session stdio` is gone, and with it serving over the tool's own standard input and output. A session is no longer the app's child and does not end with the app: it listens on a Unix socket, and the app connects to it. What is still as written here: the program and how it is built and embedded, the transport, with one more way in for a socket, SIGPIPE, the log, and what a tab does when its session is gone, with more kinds of loss. The pipes and `Foundation.Process` code is kept under another name (`SessionBridgeLauncher`), for a program that carries the protocol on its standard input and output: `hangar-session connect`, and `ssh` in 0.5.

```
Hangar.app                                         hangar-session (one per tab on the relay)
RelayedShell ─► SessionClient ─► DescriptorTransport ══ pipe ══► stdin ─► SessionServer ─► RelaySession ─► pty ─► shell
      ▲                                  ▲                                                      │
      └────── outputs ◄── listener ◄─────┴══════════ pipe ◄══ stdout ◄──────── frames ◄─────────┘
```

**No fallback.** A tab on the relay runs in `hangar-session` or not at all (decided on 2026-12-03). When the process cannot be started or goes away, the tab says so in its terminal and stays open. Nothing runs inside the app instead: `MemoryPipeEnd` and `SessionClient.inApp()` are in `HangarTests/Support/` now.

**The program.** A second target, `hangar-session`, a command-line tool. It is made of `HangarSession/main.swift` and of `Hangar/Terminal/Relay/`, the same sources the app compiles. `main` has a few lines: the log, a call to `SessionProcess.run`, and `exit`. Everything else is in `Relay/Process/`, where the app's tests reach it.

- **The same four Swift settings as the app**, `MainActor` default isolation among them: a source file means the same in both programs. `SWIFT_APPROACHABLE_CONCURRENCY` changes where a `nonisolated async` function runs, so it must not differ.
- **In `project.xcproj`** the `Hangar` folder stays the app's, and `Hangar/Terminal/Relay` has a second folder entry of its own, with `hangar-session` as its only member. Two other spellings were tried and are not honoured by Xcode 27.2: a folder path in a `membership-exceptions` `inclusions` list for the tool compiled nothing from it, and a folder path in the app's `exclusions` with both targets on the nested entry gave the app every file twice ("Skipping duplicate build file", once per file).
- **It is embedded** at `Hangar.app/Contents/MacOS/hangar-session`, by a copy phase to the executables folder that signs on copy, and found with `Bundle.main.url(forAuxiliaryExecutable:)`. `codesign --verify --deep --strict` accepts the app, debug and release, signed ad hoc in the VM. The release tool has the hardened runtime (`flags=0x10002(adhoc,runtime)`).
- **It links SwiftTerm statically** (`otool -L` shows no `@rpath`), and through it AppKit, Metal and CoreText, which a program without a window never uses. 17.8 MB in a debug build, 12 MB in a release build.
- **Its command line is `hangar-session stdio`.** Anything else prints the usage and exits with `EX_USAGE` (64), and so does `stdio` with a terminal on standard input or on standard output: frames are never read from a terminal, nor written to one. `serve <socket>` and `connect <socket>` are #57's.

**The descriptors, before anything else runs** (`StandardStreams`). The protocol cannot stay on descriptors 0 and 1: SwiftTerm prints to standard output in places (`LocalProcess.swift` 339, `Terminal.swift` 5506, 8118 and 8941 at `6d86d9f`), and a line of text between two frames ends the connection.

- Both are duplicated to numbers of 3 or more, with `F_DUPFD_CLOEXEC`. Descriptor 1 then goes where standard error goes, and descriptor 0 reads `/dev/null`.
- **Close-on-exec is what makes the end of a session visible.** SwiftTerm starts the shell with `forkpty` and `execve` and closes nothing first (`Pty.swift` 113–139 at `6d86d9f`). A protocol descriptor without the flag would be held by the shell and by every program in it, and the app would not read the end when `hangar-session` dies.
- The app's side needs the same care (`SessionPipes`): all four ends of the two pipes get `FD_CLOEXEC` when they are made, on the main actor, where the app forks the shells of its other tabs. Without it a tab on the old view would hold the app's end of another tab's pipe, and that session would not see the app go.

**The transport** (`DescriptorTransport`, in `Relay/Process/`, because it needs Darwin and `Wire/` imports none). It owns two descriptors, both set not to block.

- **Reading:** `FileHandle.readabilityHandler` says when there is something to read, and the handler reads with `read(2)`, 64 KiB at a time and 16 reads a call. Not `availableData`, which waits and raises an Objective-C exception on an error. What arrives is the stream the protocol reads. The flag that ends reading is set under the lock the handler reads under, so the descriptor is never closed in the middle of a read, nor read once its number may be another file's.
- **Writing:** `send` puts the bytes in a queue and wakes one writer task. It makes no system call and never waits, so the client calls it on the main actor. The task writes with `write(2)` until the queue is empty or the pipe is full. On a full pipe it sets `writeabilityHandler`, which only wakes it, and takes the handler away when nothing waits. Only the task sets the handler and only the task closes the descriptor.
- **The queue takes more while less than 16 MiB waits** (`SendQueue`). A send that is refused means the peer has stopped reading: the connection is given up in both directions, and the log says how much waited. The limit is on what waits already, and not on what is sent: one send is taken whole whatever its size. A paste goes out in one send, and as first built, with the limit on the sum, a paste of 16 MiB or more was refused by an empty queue and ended the shell of a session that was reading. A peer that reads never lets 16 MiB wait: a paint is a few megabytes with a long scrollback, beside the megabyte of output that may be on its way.
- **Three ends of writing.** `close()`: what was sent is still written, then the descriptor closes. A write error, which is what a peer that is gone gives (`EPIPE`): the queue is dropped, and reading goes on to its own end, so a `CLOSE` the peer sent before it went is still read. An overflow or `cut()`: both directions are over.
- **`drained()`** returns once nothing waits to be written. A process that is about to exit waits for it, or its last frame, the `CLOSE` with the reason, would be lost. `serve` gives it five seconds, then cuts.
- **No queue of ours and no blocked thread.** The handlers run on `FileHandle`'s own queues, the writer is a task, and the rest is locks (`Mutex`).
- **The writer task holds the transport until writing is over**, so whoever holds a transport closes it: the client in `close` and when it goes, the server at the end of `run`.
- **A socket** is one descriptor for both directions, and the two ends are closed apart here. Since #57 `init(socket:)` reads from the descriptor and writes to a duplicate (§12.6).

**SIGPIPE, in both programs.** Writing to a pipe nobody reads ends a process that did not ask otherwise. The transport sets `F_SETNOSIGPIPE` on the descriptor it writes to, which is what keeps the app alive when it types into a tab whose session was killed. `hangar-session` also ignores the signal, for SwiftTerm's writes to the pty.

**Signals and exit statuses** (`SessionProcess`). `SIGTERM` and `SIGHUP` are ignored and watched: a dispatch source for each, wrapped as a stream of numbers (`SignalStream`), with no queue of ours. That is the one use of Dispatch, because a signal handler may do next to nothing. The shell does not inherit the ignoring: SwiftTerm resets every signal in the forked child (`Pty.swift` 113–131).

`serve` races the server against the first signal. On a signal it ends the shell and closes the connection, so the server comes to its end the way it always does. Then, in every case: the shell is ended, what was sent last is given time to leave, and the process stays until the shell is gone, for ten seconds at most. It stays because what kills a shell that ignores the hangup, three seconds after it, runs in the process (`ShellPty`).

| Exit status | When |
|---|---|
| 0 | The connection ended: the window let go, went away, or sent what cannot be read |
| 64 (`EX_USAGE`) | Started with anything but `stdio`, or with a terminal on standard input |
| 71 (`EX_OSERR`) | The descriptors could not be set up |
| 143, 129 | `SIGTERM`, `SIGHUP`: 128 plus the signal |

What a window sent that could not be read is no exit status: it is logged, and the window is told in `CLOSE`.

**The log.** A program the app starts has no terminal, and a GUI app's standard error goes nowhere, so `hangar-session` writes to the system's log under its own name, with the app's subsystem and the category `Session`. The server and the transport are handed a log for it (`SessionLog`, a closure that takes a level and a line), so `Wire/` still knows nothing of `os`. The server says who the window is and which version is spoken, what could not be read, and how the connection ended: the window let go, the connection ended, or it was cut in the middle of a frame, which is an app that died while writing. What went wrong is written as an error and what merely happened as a notice, in the tool as in the app. Lines carry reasons and numbers, never what was typed or printed, nor the environment. A crash leaves the system's crash report for `hangar-session`, and the app logs the signal that ended the process.

**Starting it, and its end** (`SessionProcessLauncher`, behind `SessionLaunching`, with a fake). `TerminalSessions` asks the launcher for the session of a tab whose shell kind is `relayed`, and hands it to the tab's `TerminalSession`, which no longer reads the setting: the state says which way a tab's shell runs (`TabShellKind`), and the effect that starts the session carries it.

- **`Foundation.Process`** with two pipes made with `pipe(2)`, `stdio` as the only argument, standard error inherited, and the app's environment without what is about the app's own run (`DYLD_*`, `__XCODE_*` and the rest `ShellEnvironment` leaves behind). The shell's own environment, its directory and its name still travel in the protocol's `start`, built by the app as before (#63).
- **Once the process runs, the app closes the child's two ends**, so the process alone holds them, and its going away is the end of what the app reads.
- **`terminationHandler` takes the process's end**, without a thread or a queue of ours. A task holds the `Process` until then and logs how it went: status 0 as a notice, another status or a signal as an error.
- **Starting takes about a millisecond** on the main actor, by the log's times.

**Quitting does nothing for it.** When the app quits, is killed or crashes, its descriptors close. Each session process reads the end of its input, the server's connection ends, `serve` ends the shell and the process exits. It holds because nobody else holds the pipes. A shell that ignores the hangup lives up to ten seconds longer. There is no watchdog: #57 changes these lifetimes anyway.

**A tab whose session is gone** (`SessionLoss`). Before, `outputs` ended and the tab did nothing. Now the client knows why it ended, by the time it ends:

| What ended the connection | The loss |
|---|---|
| The window let go (`close`, or the client was dropped), wherever the session was in what it wrote | none |
| The transport ended otherwise: the process is gone | `connectionLost` |
| A `CLOSE` from the session, or bytes that cannot be read | `connectionLost` |
| A `CLOSE` with the reason `version`, or a `hello` with no version in common | `otherVersion` |
| No process could be started | `couldNotStart(SessionLaunchError)`, from a session side that never was one (`LostSession`) |

- **`ShellRelaying` got one property, `loss`.** Nothing changed on the wire and there is no new `RelayOutput`. What the client and its listener know of the connection is one phase, open, let go or lost (`SessionConnectionState`), and whether an end is a loss is decided there, once.
- **The tab says it in its terminal**, with a line fed to the view directly, because the session it would go through is what is gone: "This tab's session ended unexpectedly. Close the tab and open a new one.", "This tab's session could not be started: …", or the line about another version. A program's status is withdrawn, so no dot stays for good. What the program that went with the session had set in the view is taken back first: a full-screen program's screen, which the view itself is asked about, its style, the mouse it read and the cursor it hid, so the line is on the shell's screen under what was there. What is below the line is erased: a program that took the screen with `?47h` or `?1047h` saved no cursor, and leaves it at the top, and one that draws on the shell's screen, as Claude Code does, has rows of its own below the cursor. The tab stays open, nothing asks before it closes, and no reducer or state changed. The loss carries what went wrong as a value, and the words are made from it on the window's side.
- **A tab without a view** gets the view that waited for a paint, or the next one that is attached, unpainted and with the line. **A tab with a view keeps it**, with what the lost session had shown: a fresh view could only be empty.
- **"Cut in the middle of a frame" is no error by itself any more.** Over a real pipe a window that closes often finds its session in the middle of a write. The client says "the window let go" before it closes the transport, and the listener decides on that: an end after it is a notice, and an end without it is a loss, inside a frame or not.

**Tested.** `SendQueue` and the transport on real pipes: order, bytes written three at a time, four megabytes to a peer that reads slowly, the drain, the overflow, a peer that is gone (which would end the test process with SIGPIPE if the flag did not hold), and two hundred transports closed under load, each closing both descriptors. Every case of `SessionProtocolTests` also runs over two real pipes. `StandardStreams` with pipes in place of descriptors 0, 1 and 2. `SessionProcess.serve` inside the test process, with a shell that starts nothing and signals from a stream. And the built program itself, started from the app the tests run in (`SessionProcessLauncherTests`): a title set through its headless terminal comes back, `close` gives status 0, `SIGKILL` is a loss and writing after it ends nothing, `SIGTERM` gives 143, and `/bin/pwd` in a temporary folder prints that folder and is reported as ended with 0. That last one is the only test that starts a program on a pty, to check `forkpty` in the tool. The wait before the exit is tested there too, by a window that reads late: the test has the program show more than a pipe holds, reads none of it, sends what cannot be read, and then finds the `CLOSE` behind everything else. Taken out of the code, the wait fails that test.

**Seen in the app**, in the VM, one short try each, with `experimental-relay = true`:

- **A tab** got one `hangar-session` with one `zsh`, and the app had no shell of its own. Both ends logged the same emulator, `SwiftTerm+6d86d9f71f35:`, so the repaint can still be compared.
- **Throughput, release builds, a window of 900 by 450 points.** `sh -c 'seq -f %.0f 1 3000000'` took 4.13, 4.28 and 4.14 s with the session process, and 4.17, 4.15 and 4.14 s in a release build of `568c04c`, with the session inside the app. `seq` used 98% of a core both times: the two pipes and the second process do not hold it up.
- **`yes`, release builds.** The app sat at 120 to 140% of a core and the session process at 165 to 190%, and `yes` itself got 32 to 37%. In `568c04c` the app sat at 200% and `yes` got 6%: with the headless terminal in a process of its own, more gets through. ⌃C stopped it within a second, both processes went back to 0.0%, and the memory of neither grew.
- **A session process weighs** 12 MB resident and 3.3 MB of its own (`footprint`) at a prompt, with six or seven threads, in a release build.
- **`kill -9` of a session process:** the tab showed its line under what it had shown and stayed, the app went on, the log named signal 9, and the shell was gone at once: its pty closed with the process.
- **Quitting, and `kill -9` of the app**, with three tabs: no `hangar-session` and no shell was left a second later.
- **A paste of twenty megabytes** into `cat > file` in a tab arrived byte for byte, in six seconds, and the tab went on working. Before the queue's rule was changed, a send of that size was refused and the session lost.
- **`kill -9` of the session of a tab that ran `vim`** with the mouse on: `vim`'s screen went, the shell's screen from before it came back, and the line stood under the `vim` command in the terminal's own colors.
- **The write handler does not spin.** It fires for as long as the pipe has room and it is set, so it can fire more than once before the writer task has run. Sampled for three seconds while `yes` printed, with the app reading as fast as it could: of 1345 samples a thread, `FileHandle`'s monitoring queue had 1 and the writer task 4.
- **A terminal on standard output alone** (`hangar-session stdio < /dev/null` over `ssh -tt`) gets the usage and status 64.

**What does not fit behind the protocol** (#59's open question), found while building:

- **Who asks for the microphone.** A program in a tab now runs under `hangar-session`, not under the app. The tool has the app's audio-input entitlement, and macOS should hold the app responsible for its child, so the question should still name Hangar. Only a real Mac shows it (S-17): the VM refuses to prompt. For #57 it is open again, because a detached session is nobody's child.
- **Debugging.** The debugger that runs the app does not see the session side: a breakpoint in `Relay/` is not hit, its log is under another process name, and its crashes are another program's reports. The session side still runs inside the test process, where it can be stepped through.
- **Memory is per tab now**, a few megabytes each, where the app held every headless terminal before. The tool links AppKit and Metal through SwiftTerm and uses neither. A SwiftTerm product without the views would make the tool smaller.
- **The shell count of the manual cases** is no longer a `pgrep` for the app's children: a tab's shell is the child of its `hangar-session`.
- **What the app's environment must not pass on.** Xcode injects libraries into the app it runs (`DYLD_*`). The session process is started without them, as the shells are.
- **`Bundle.main` is not the app there.** The tool has no bundle and no Info.plist. What needs the app's version, `TERM_PROGRAM_VERSION`, is built on the app's side and travels in `start`.
- **Text for the person** cannot come from the session side, which has no string catalog. The loss is worded by the window's side, from a value.
- **A window that closes stops reading at once**, while its session may still be writing. The session then logs "Nothing reads the connection any more", which is no failure.
- **The process inspector** needs nothing new: the app asks the system about the pids the session reports, which works for any process of the same user (§12.4).
- **Linux.** `TerminalSize`, `ShellProcesses`, `ShellPty` and `ShellPipe` still import Darwin unguarded, and `Relay/Process/` adds `F_SETNOSIGPIPE`, which Linux does not have (`MSG_NOSIGNAL` or ignoring the signal stand in for it there). Left for 0.5, and done in #101 (§12.8).

**Left for #57.** A session that outlives its window needs what §12.4 lists, and from this step: a transport over one socket descriptor; a process that is not the app's child, so `setsid`, no inherited descriptors, and another way to learn of its end than `terminationHandler`; `SIGHUP` ignored for good and not turned into an exit; the looks at the shell paused while no window is connected; and a decision on what a tab falls back to when sessions cannot run, which is "nothing" here. All of it is built in §12.6, but for one: the app does not learn of a session's end at all, only of its connection's.

### 12.6 Sessions that outlive the app, as built (#57)

Built on 2026-12-04, SwiftTerm at `6d86d9f`. A tab with `experimental-relay` now runs in a session that outlives the app: quitting leaves its shell running, and the next launch shows the tab as it is by then. There are two modes and no third: the old in-app view, which is the default and untouched, and a session in a detached `hangar-session` behind a Unix socket. The protocol of §12.4 is the same, at version 1.

```
Hangar.app                                               hangar-session serve (one per tab, nobody's child)
RelayedShell ─► SessionClient ─► DescriptorTransport ══ socket ══► SessionServer ─► RelaySession ─► pty ─► shell
      ▲                                  ▲                 ▲              │
      └────── outputs ◄── listener ◄─────┘        SessionListener      SessionLifetime: done?
```

**Three commands.** Anything else, a socket's path that is not absolute, or one longer than 103 bytes, prints the usage or a message to standard error and exits with 64. `stdio` is now "anything else". Since #101 a session can also be asked for by a name in place of its socket's path, and `connect` has one more status, 77 (§12.8).

| Command | What it does |
|---|---|
| `start <socket>` | Starts a second copy of the program as the session, cut loose from whoever asked, waits until it listens, prints the session's process id and exits. This is what the app runs, as an ordinary `Process`, and what a remote host is asked to run in 0.5 |
| `serve <socket> [--ready-fd N]` | The session itself. Only `start` runs it. Without the option it serves in the foreground, to look at it |
| `connect <socket>` | Passes bytes between its standard input and output and the socket, both ways, as they are (`SessionProcess+Bridging`). For 0.5: `ssh host hangar-session connect <socket>`. The app does not run it, a test does. With a terminal on standard input or output it prints the usage |

| Exit status | When |
|---|---|
| 0 | `start`: the session listens, and its pid is on standard output. `serve`: the session was done. `connect`: the connection ended |
| 64 `EX_USAGE` | Wrong arguments, or a path that is not absolute or too long ("the socket's path is 104 bytes long, and at most 103 fit") |
| 69 `EX_UNAVAILABLE` | `start`, `serve`: the session could not listen, with its reason, such as "a session listens there already". `connect`: "no session listens on …", which is how 0.5 tells "host reached, session gone" from a host that cannot be reached |
| 70 `EX_SOFTWARE` | `start`: the session ended before it said anything |
| 71 `EX_OSERR` | A pipe, a descriptor or the session's process could not be made |
| 75 `EX_TEMPFAIL` | `start`: nothing within 5 s, and the session was killed |
| 143 | `serve`: SIGTERM ended the session |

**How `start` detaches** (`SessionStarter`). `posix_spawn` of the program's own path with `serve`, never `fork`:

- **`POSIX_SPAWN_SETSID`**: a session and a process group of its own, no controlling terminal.
- **`POSIX_SPAWN_CLOEXEC_DEFAULT`**, with `/dev/null` opened on descriptors 0, 1 and 2 and one pipe inherited (`posix_spawn_file_actions_addinherit_np`): the session holds nothing of the app's. `lsof` of a session shows `/dev/null` three times, its socket, and later the pty and the connection. So `StandardStreams` has no work to do in `serve`, and is kept for `connect`.
- **Signals at their defaults, but for SIGHUP**, which `start` ignores before it spawns and the session keeps ignored: there is no moment in which a hangup ends it. The shell does not inherit that, because SwiftTerm resets every signal in the forked child (`Pty.swift` 113–131). X-116 checks it.
- **The pipe's ends are above descriptor 2**, moved there with `F_DUPFD_CLOEXEC`: whoever runs `start >&-` would otherwise get the pipe on a standard descriptor, where the session's `/dev/null` and the printed pid land.
- **Readiness** is one line on the pipe: `ready`, or `error: …`. The pipe ending without a line means the session died. `start` reads it without a blocked thread: the descriptor does not block, and `FileHandle.readabilityHandler` says when. The plan named `FileHandle.bytes.lines` for it, which reads with a blocking `read` inside Foundation and cannot be raced against a time.
- **Signals are watched before `ready` is written.** As first built the dispatch sources were made after it, and a SIGTERM in between was one that was ignored: a session whose tab closed while it started lived on for half a minute. A unit test found it.
- None of this decides whether macOS lets the session outlive the app (§12.7). After an update of the app the session's own file is gone, so it never starts itself again and loads nothing from the bundle.

**The socket** (`SessionSocket`, `SessionListener`, `SessionPeer`, `SessionSocketError`).

- **Where.** `<user's temporary folder>/hangar/<UUID>` for a release build and `…/hangar-debug/<UUID>` for a debug build (`SessionSockets`, `SessionBuild`). The unit tests use `…/hangar-tests/`. The longest path is 98 bytes with the 49 of a temporary folder on macOS, of the 103 an address holds. The folder is asked of the system (`confstr(_CS_DARWIN_USER_TEMP_DIR)`), not read from `TMPDIR`, which a shell the app was started from may have changed, and not resolved, which adds eight bytes. The name is a UUID the launcher makes, not the tab's id: tab ids repeat across layouts and change when a tab moves.
- **The folder** is made with `0700` when missing. One that is there has to be a folder of this user's, not a link, and nobody else's to use: a mode with bits for others is refused, with a message, and the folder is never changed. (The plan had the session set such a folder to `0700`. Decided otherwise on 2026-12-04, after the first review: `start ~/x` by hand would have changed the mode of the home folder.) The socket is `0600`. A connection from another user is closed (`getpeereid`). No file is kept beside the socket: macOS cleans regular files there after three days (§12.7). The pid of a session is read from its socket (`LOCAL_PEERPID`).
- **A file that is there already** is connected to first. A connection means a session listens: `inUse`, and it is left alone. What nobody listens on is removed: the socket of a session that is gone (`ECONNREFUSED`), and a file that is no socket (`ENOTSOCK`). Any other failure to connect removes nothing. The app's `rejoin` keeps to the same two.
- **The socket is bound under another name and renamed once it listens** (`.<pid>` in the same folder), with a rename that replaces nothing (`renamex_np`, `RENAME_EXCL`): of two sessions started for one path at once, the second finds the name taken, says `inUse`, and the first stays findable. A socket that is bound and does not listen yet refuses a connection, as a dead session's does, and an app that looked in that moment would take the session for gone and start a second one. Whatever fails after the `bind`, no file of the try is left.
- **Listening.** The descriptor does not block, and `FileHandle.readabilityHandler` says when a connection waits, which it does for a listening socket: the fallback, a dispatch read source, was not needed. The handler only yields into a stream. When accepting fails in a way that would repeat, as with no descriptor left, the handler is taken away and the log says so once, and the next look at the socket puts it back. The connection is accepted in the server's actor (`SessionServer.withoutForking`), where the shell is started, because `accept` does not pass on close-on-exec: no shell is forked between the accept and the flag. In the app the same holds on the main actor, where it forks the shells of the old view.
- **A connection that is closed before it was accepted is no window.** macOS drops it from the queue, and the session never sees it, or the session accepts it and finds that the system names nobody at its other end, and does not serve it. So whoever only asks whether a session listens, as `start` on a socket in use does, takes the session from nobody. A session that was started and whose client closes its connection at once is not ended by that either: the launcher ends it with SIGTERM when its tab closed meanwhile.
- **A socket whose file is gone is made again** (`restoreIfLost`): the session looks when a connection ends, every 30 s while no window is connected, and at SIGUSR1. Without it a tool that cleans temporary folders while the app is quit would make the next launch start a second session beside a live one. Open connections are not touched.
- **Buffers.** `SO_SNDBUF` and `SO_RCVBUF` are 256 KiB on both ends: a local socket has 8 KiB, an eighth of a pipe's.

**The transport over a socket.** `DescriptorTransport.init(socket:)` reads from the descriptor and writes to a duplicate (`F_DUPFD_CLOEXEC`), so the two directions are closed apart as with two pipes: `close()` closes the reading one at once and the writing one after the flush, and the peer reads the end when both are closed. The three ends of writing in §12.5 hold unchanged, and writing to a peer that is gone raises no SIGPIPE.

**The server serves one window after another** (`SessionServer`, three files).

- **`run()`** hands on the session's outputs for the session's whole life, and is never cancelled. **`serve(_:)`** takes one connection to its end, in a task of its own. What is kept per connection (`Connection`: its number, its transport, the agreement, `unshown`) starts anew with each.
- **A second connection replaces the first**, which is told so with `CLOSE` `replaced`. This happens when the connection is accepted, before the new window said anything. So a connection that says nothing also takes the session from its window, if the session accepts it before it is closed: `hangar-session connect` by hand does (X-118).
- **At the end of a connection** the server gives back `unshown`, tells the relay that the window is gone (`windowDisconnected`), and the session goes on. A connection whose window never said `hello` was no window to the session, and the relay is told nothing.
- **Whose an output is.** The session's outputs are one stream, whoever is connected. A window gets them from the place where the session took in that it connected, which the relay marks (`RelayOutput.windowConnected`, sent as `processes`). What comes before is for nobody, and the whole `read` is given back for it. The plan had a flag per connection for this (`showsOutput`). The marker replaced it, because the flag let the news that the first window is gone reach a window that had replaced it, and took that window's terminal away. With the marker no flag is needed: the relay shows a tab without a window's terminal nothing, from where one window went to where the next attaches. One thing from before a window's place is still told to it, right after the marker: that the shell ended, or could not be started. A window that connects while the shell ends would otherwise show a terminal nothing runs in, for good.
- **`processes` at connect, always**, changed or not: this window was told nothing. Title and status come with the paint. The shell's end is not told at connect: a session whose shell ended and has no window is gone.
- **`start` once.** A second one is logged and dropped.
- **No looks without a window.** The relay asks the pty nothing while no window is connected, with a read either, and takes its looks up again when one connects.
- **`restyle` with `if_changed`.** A window that connects to a session that ran without it does not know what the session was styled with, and telling the same colours again would take back what a program set. It says its colours with `"if_changed":true`, and the session takes them only if they are other ones. An older session ignores the field.
- **Events for whoever runs the session** (`SessionServerEvent`): `windowConnected`, `windowGone`, `shellStarted`, `shellEnded`. The process does not poll its shell.

**When a session is done** (`SessionLifetime`, a value that folds those events).

| What happens | What the session does |
|---|---|
| A connection ends, by `CLOSE`, by its end, or by what cannot be read, and the shell runs | Goes on without a window, and looks at its socket. Log: "No window is connected: the shell runs on" |
| A connection ends and no shell runs | Ends, status 0 |
| The shell ends with no window connected | Ends, status 0 |
| The shell ends with a window connected | Serves on until that window goes: the app's "ended right after it started" travels through the session |
| No window said `hello` within 30 s of listening, and no shell runs | Ends, status 0. Whoever started it is gone |
| SIGTERM | Removes the socket, tells a connected window `CLOSE` `terminated`, ends the shell, waits for what it said to leave (5 s) and for the shell (10 s, by the server's event), exits 143 |
| SIGUSR1 | Looks at its socket |
| SIGHUP | Nothing |

Ending always removes the socket first, so no window arrives at a session on its way out.

**Versions.** Each end works out once what the two have in common (`WireAgreement`: version, common features, same emulator), from the two `hello`s. Everything #57 added is additive, so the version is still 1: two `CLOSE` reasons, `processes` at connect, `if_changed`, and one feature name, `paint-1` (`WireFeature`), which a build raises when it changes what the painter or the fingerprint produce. A paint's fingerprint is kept only between equal emulators that name the same paint feature.

- **Frozen from here on:** the frame header; `hello` as the first frame each way, with `version` and `min_version`; `CLOSE` with a `reason`.
- **A `CLOSE` reason a window does not know** means that the session is there and ended this connection, and never that the session is gone: only `terminated` says that. The app takes it as `otherVersion`, and the tab stays and says so. As first built it was taken as `sessionEnded`, which at a launch starts a new session, and would have put a second one, with `claude --resume`, beside a newer session that runs.
- **An app that cannot speak to a session ends it with SIGTERM**, to the pid behind its socket. This replaces "freeze `terminate`" and the pid file.
- **What a newer app has to expect of a session of 0.4**, which it may meet for as long as that session's shell runs, beside the three frozen things:
  - **Where it is:** `<user's temporary folder>/hangar/<UUID>` or `…/hangar-debug/<UUID>`, and `layout.json` names it as `session.id` and `session.folder`, with the folder's name being `hangar` or `hangar-debug`.
  - **SIGTERM means "end", shell included**, and it answers nothing else: there is no other way to end it without speaking version 1.
  - **It skips what it does not know:** a frame of an unknown kind or channel, a message of an unknown `type`, a field or a name inside a message. It does not skip a message of a known type without its body, which ends the connection.
  - **A connection takes the session from its window when it is accepted**, before it said `hello`.
  - **At connect it tells `processes` and nothing else.** Title and status come with the paint, which the window has to ask for with `attach`.
  - **It ends when its shell ends without a window**, and when its window goes without a shell. So no session of 0.4 is there whose shell has ended, unless a window is connected to it.
- **Not built:** "the newer side holds back until it has the peer's `hello`". Nothing needs it while versions are additive. Its place is the client's queue before its connection.

**What a tab keeps.** `TabRelay.session` is a `SessionID` (the build and a UUID), told by `TerminalEvent.sessionStarted`, and saved with the tab as `"session": {"id": "<UUID>", "folder": "hangar-debug"}`, whatever the two restore settings say. Beside them `"seen": "done"` or `"failed"` is saved once the person had the tab in front of them after its program finished or failed (`WorkspaceTab.seenOutcome`): the next launch marks the tab only if the program has come to something else since, or was not seen. As first built, a tab whose program had finished was marked again at every launch. The path is put together at run time. The folder is saved so that a build finds a session the other build started. The layout's version stays 1.

**The launch.** `launch` returns at once: the tab has its client before the session exists (`SessionClient` without a transport), and what it tells it waits in order behind the `hello`. A task runs `hangar-session start` (`ProcessRunner.result`, which prints into files, so the session that is left behind holds nothing up), connects on the main actor, and hands the client its connection. Whatever fails is a loss the client tells.

**The next launch.** Every restored tab with a saved session connects at once (`rejoin`) and asks for its paint, selected or not.

- **Alive:** the tab is painted, and takes the title and the status from the paint (`.attached(title:status:)`). What finished, failed or asks for input while the app was closed marks the tab, without a sound. Claude Code is not resumed: with Claude Code there its session is asked for, and otherwise the saved one is forgotten.
- **Gone** (`unreachable`: nothing listens, or the connection ends before `hello`; or `sessionEnded`: the session ended between the connect and its paint, or said `terminated`): the reducer replaces the session with a new one in the saved folder, as the setting says now, and checks and resumes the Claude Code session as for any restored tab.
- **There and not to be spoken to** (another version, or what cannot be read): the tab says so and starts nothing. Closing it ends that session with SIGTERM.

**`SessionLoss`**, by what ended the connection:

| What ended it | Loss | What the tab says |
|---|---|---|
| Nothing listens, or the end came before `hello` | `unreachable` | Replaced by a new session at launch. Otherwise "This tab's session could not be reached." |
| The end after `hello` without `CLOSE`; `CLOSE` `terminated` | `sessionEnded` | "This tab's session ended unexpectedly. Close the tab and open a new one." |
| `CLOSE` `protocol`; bytes that cannot be read; no `hello` within 10 s | `protocolError` | "This tab's session cannot be spoken to. Closing the tab ends it." |
| `CLOSE` `replaced` | `replaced` | "This tab's session is now shown in another Hangar. Closing this tab leaves it running." |
| `CLOSE` `version`; no version in common; `CLOSE` with a reason this build does not know | `otherVersion` | "… speaks another version of Hangar's session protocol. Closing the tab ends it." |
| No session could be started | `couldNotStart` | "This tab's session could not be started: …" |

The state knows it too: `TabRelayPhase` is `rejoining`, `attached`, `detached` or `lost(SessionLoss)`, and Reattach and Detach are greyed on a tab that is not connected. A tab without a view that loses its session reports that first and is handed a view to say it in when its state asks, so that a tab whose session is gone at launch shows nothing before its new session.

**Quitting** leaves session tabs running, and "Quit Hangar?" asks about the old-view tabs alone. With no layout kept (`window-save-state = never`, or a layout that must be left alone), nobody would find the sessions again, and quitting ends each with SIGTERM. Closing a tab or a workspace ends its sessions as before. What the questions say is #61.

**Which sessions are ended by their process** is decided by the reducer, from `TabRelayPhase`, and carried in an effect that names the session (`TabsEffect.endSessionNow(tab, SessionID)`): when a tab closes, the session of a tab lost as `otherVersion` or `protocolError`, which the tab cannot tell to end; when the app quits and keeps no layout, also the sessions of tabs that are attached, detached or still finding theirs. Never one that another Hangar shows, or that is gone. A second notice that the app quits ends nothing: the rule looks at whether a layout is kept, not at whether it is still being saved. The launcher then ends the session by the process it had connected to, which it noted with its start time (`SessionProcessMark`, `SessionSocket+Ending`), so that a number that another program has by now gets no signal, and falls back to whoever listens on the socket. By the process first, because a session that has a window does not notice that its socket's file is gone. The launcher keeps the mark for as long as the tab's client is open, and forgets it when the next session is started after the tab closed. An end the app asked for is a notice in its log, "was told to end" and "ended the connection, as it was told to"; `terminated` from a session nobody here told is an error, as before.

**A tab that closes within milliseconds of opening** may let go before its session has taken the connection. macOS drops such a connection, the session never sees it, and ends half a minute later for want of a first window. A tab that closes before the launcher connected is handled: the launcher ends that session.

**Tests.** A session outlives the test that started it, so every test that starts the real tool runs inside `SessionSandbox.run`, which kills what the test started and removes its sockets, also when the test fails, and first ends what an earlier test process left in the tests' folder. The session process is tested in the test's own process too, on a real listener with a shell that starts nothing and short times, for every row of the table above. `/bin/cat` stands for a shell that stays.

**Seen in the app**, in the VM, one short try each, with `experimental-relay = true`:

- **A new tab** started a session in 150 ms from "runs in a session of its own" to "was started, process N" in the log: `ProcessRunner` does not wait for the session that `start` leaves behind. The session's parent was 1, its `zsh` was its child, the socket was in `hangar-debug/` with the name `layout.json` has under `session`, and the folder was `0700`.
- **Quit and launch, debug build, one tab at a prompt.** After the quit the session and its `zsh` were there, and its log said "The connection to the window ended" and "No window is connected: the shell runs on". The launch logged "was found, process N" with the same pid and "The repaint was read (6951 bytes, in 1 ms)", and the window showed the prompt. The more telling cases, with programs at work and many tabs, are X-100 to X-124.
- **The release tool, signed ad hoc with the hardened runtime** (`flags=0x10002(adhoc,runtime)`): `start` printed a pid and exited 0, and `lsof` of the session showed `/dev/null` on 0, 1 and 2, its socket, one more unix socket that is the system's, and with a shell the pty and SwiftTerm's four pipes. Nothing of whoever started it.
- **Throughput, release builds, a window of 900 by 450 points.** `sh -c 'seq -f %.0f 1 3000000'` took 4.03, 3.98 and 3.98 s over the socket, and 4.01 and 4.03 s in a release build of `8ad0fe5`, over two pipes (a third run there was lost to the VNC connection). The socket is not slower.
- **By hand, with the built tool** and a script that played the window through `hangar-session connect`: `start` gave a pid whose parent was 1; a window started `/bin/cat`, typed, and went without a word, and the session and `cat` ran on; a second window was told the same shell pid at connect, was painted (6920 bytes) and typed into the same `cat`; the socket's file, deleted, was back a second after SIGUSR1, and by itself after about 40 s; SIGTERM left no session, no shell and no socket; a session killed with `kill -9` left its socket's file, on which `connect` exited 69 and the next `start` listened; and `start` on a socket in use exited 69 and left the session there.
- **Not tried:** Xcode's stop button, which needs Xcode's window; typing latency after a relaunch; the microphone (X-124, a real Mac); logout.

### 12.7 What a detached process survives on macOS (#75)

Run by the planner on 2026-12-04 on the QA VM: macOS 27.2 (26B123), arm64, Xcode 27.2, with a small AppKit app and a helper that stood in for `hangar-session`, both signed ad hoc with the hardened runtime. The whole report is with the plans, and its sources are named at the end.

**The short answer.**

- **`setsid` does not decide survival.** A session started as §12.6 does survives a quit, `kill -9`, a crash and an update of the app. So does a plain child without `setsid`.
- **macOS 27 treats what an app leaves behind as "the app running in the background".** It finds those processes by the app's coalition, which `setsid` does not change, shows them, lets the person stop them, and ends them itself in three cases.
- **A session started through a one-shot launchd job**, which is herdr's way (`macos_launchd.rs` 1 at `d214843`), gets a coalition of its own, and nothing in macOS ties it to the app.

**What a session survives.** "Survived" means the same pid, its shell running, and a new connection that is answered.

| Event | Survived? | What was seen |
|---|---|---|
| Quit, by Apple event and by ⌘Q | yes | The session's parent became 1, its group and session stayed its own |
| `kill -9` of the app | yes | The same sessions answered |
| Crash, `abort()` and a Swift `fatalError` | yes | The "quit unexpectedly" dialog, and the sessions answered |
| **Force Quit window (⌘⌥Esc)** | **no** | Every session the app had started got SIGTERM within 3 ms, also those from earlier launches |
| **Dock ▸ Stop Running in Background** | **no** | SIGTERM to every session of the app, from any launch |
| **Any exit with Background App Activity off for the app** | **no** | SIGTERM a second after a quit or a `kill -9`, 32 s after a crash |
| The app's bundle replaced (moved aside, a new one moved in) | yes | The session ran on from the deleted file, and the new app connected to it |
| The helper's file overwritten in place | yes, but | The running session survived. The next `start` from that file was killed: an update must replace files, not write over them |
| Logout and login | not tested | The VM logs in automatically only at boot, and a boot empties the temporary folders |

- **The signal is one SIGTERM, to every process in the coalition:** the session and each program in its shell. Nothing follows it. A session that ignored it was alive 40 s later, with its shell's program signalled anyway, so ignoring it protects nothing.
- **So SIGTERM means "end the session"** (§12.6), shell included.

**What macOS shows.** At the app's exit the Dock keeps the app's tile with a running dot, and its menu has "Stop Running in Background". About half a minute later, the first time only, a notification says "App Running in Background". System Settings ▸ General ▸ Login Items & Extensions ▸ Background App Activity lists the app with a switch, on by default. On the third stop an alert asks whether to allow the app to run in the background in future. Activity Monitor has a plain row for each session. Apple documents the behaviour in "Managing ongoing background processes in your Mac", and names a launch agent managed with `SMAppService` for a process that must outlive its app. No opt-out is documented.

**Throttling.** None was found, on a VM: a program in a session's shell slept 100 ms in a loop and did a fixed piece of work, with the app in front, hidden and quit, and a launchd-started session beside it moved the same way. `taskinfo` was the same in all three. App Nap and efficiency cores on real hardware are not covered.

**The responsible process.** While the app runs, the app is responsible for a session. After it exits, the session is responsible for itself, with the app's path still named. Who a microphone question then names could not be checked: the VM does not ask (S-17, X-124). The tool's bundle identifier differs between Debug and Release since #57, so that the two builds' records do not mix.

**Sockets, and what macOS cleans.**

- **Length.** `sun_path` holds 104 bytes with its NUL. `$TMPDIR` is 49 bytes, so `hangar-sessions-debug/<UUID>.sock` (112) does not fit, and `hangar-debug/<UUID>` (98) does.
- **`$TMPDIR`** is cleaned by `dirhelper` daily: regular files whose creation and last access are both older than three days. Sockets, links and folders are skipped. `/tmp` is cleaned of regular files the same way. Both are emptied at boot.
- **So a socket and its folder are not deleted under a session**, however long it runs, and a regular file beside it is, after three days without being read. Hence no pid file.
- **tmux** did not notice its deleted socket, and re-created it at SIGUSR1. Hangar's session does both: it looks, and it takes the signal.

**Three ways to live through the three "no" rows**, and the one that was taken:

1. **Accept it**, which is what 0.4 does (decided 2026-12-04). Sessions live while the person leaves Background App Activity on, and end on the Dock's stop and on Force Quit. The next launch finds them gone, starts new ones and resumes Claude Code.
2. **A one-shot launchd job, as herdr does.** It survives all three and shows nothing, and works against what Apple's article asks for.
3. **A launch agent registered with `SMAppService`**, the route Apple names. Not tested then. It was taken in 0.4.1: §12.10 (#79).

**Sources.** The report is `75-spike.md` beside the plans, and the helper, the app, the scripts and the results are in `~/work/spikes/75/` on the machine the work is done on: `helper/main.swift` has `start` with the spawn flags and the ready pipe, `common.swift` the socket calls and `LOCAL_PEERPID`.

### 12.8 hangar-session on Linux, as built (#101)

Built on 2026-12-05, SwiftTerm at `6d86d9f`. `hangar-session` builds for Linux as one static program for each CPU, from the sources the app compiles, and does there what it does on a Mac: `start`, `serve` and `connect`, sessions that are nobody's child, are found again, and end at SIGTERM. Nothing installs it: the person copies the file to the machine (`docs/hangar-session-on-linux.md`), and Hangar will run it there by name through ssh (#16). The app does not use any of this yet, and behaves as before.

- **Built on** the QA VM: macOS 27.2, arm64, the swift.org toolchain 6.4.2 and the static Linux SDK 0.1.0 (musl 1.2.5).
- **Run on** "the playground": Ubuntu 26.04 in an LXC container, x86_64, two CPUs, 2 GiB, kernel 7.0, systemd 259.

**The package.** `HangarSessionPackage/` holds a SwiftPM manifest, its build script, and links: `Sources/Hangar/Relay` to `Hangar/Terminal/Relay/`, `Sources/Hangar/Program` to `HangarSession/`, and under `Tests/HangarTests/` to `HangarTests/Terminal/Relay/` and `HangarTests/Support/Relay/`. SwiftPM follows them.

- **Not at the root of the repository:** a manifest there would need `path: "."`, and SwiftPM would then take the app's asset and string catalogs for resources.
- **The target is named `Hangar`**, and its product `hangar-session`: `@testable import Hangar` in the session side's tests means the same module in both builds.
- **The app's Swift settings, a third time.** Read off a verbose Xcode build of the tool: `-swift-version 5`, `-default-isolation=MainActor`, and six upcoming features, `MemberImportVisibility` and the five behind `SWIFT_APPROACHABLE_CONCURRENCY` (`NonisolatedNonsendingByDefault`, `InferIsolatedConformances`, `InferSendableFromCaptures`, `GlobalActorIsolatedTypesUsability`, `DisableOutwardActorInference`). The tests' target has them without the default isolation, as in Xcode.
- **One SwiftTerm.** The manifest names the revision, and the script stops when Xcode's `Package.resolved` names another.
- **What the package repeats is compared before anything is built.** The script stops when Xcode's Swift is not the version it builds with, when swift-testing in the manifest is at another, when the tool's four Swift settings in `project.xcproj` are no longer the ones the manifest was written for, and when the two `Package.resolved` files name different revisions of a package both use.

**What the build needs**, beside Xcode: the swift.org toolchain of Xcode's Swift version, because Xcode's own cannot use the static Linux SDK (§12.1), and that version's SDK. For Swift 6.4.2:

```
curl -LO https://download.swift.org/swift-6.4.2-release/xcode/swift-6.4.2-RELEASE/swift-6.4.2-RELEASE-osx.pkg
installer -target CurrentUserHomeDirectory -pkg swift-6.4.2-RELEASE-osx.pkg

~/Library/Developer/Toolchains/swift-6.4.2-RELEASE.xctoolchain/usr/bin/swift sdk install \
    https://download.swift.org/swift-6.4.2-release/static-sdk/swift-6.4.2-RELEASE/swift-6.4.2-RELEASE_static-linux-0.1.0.artifactbundle.tar.gz \
    --checksum 3786b179936d9cc9e266dd506bd1654176358d7b25288e243359f4d17cc4dc5a
```

The checksum is the one swift.org publishes for that release. On the VM both were there already, so these lines were not run for this.

**The build.** `HangarSessionPackage/build.sh [x86_64|aarch64|all] [--tests]`, on a Mac. It runs `swift build -c release --swift-sdk <cpu>-swift-linux-musl --product hangar-session` with the swift.org toolchain and `SWIFTTERM_EXCLUDE_APPLE=1` (§12.1), strips a copy with the toolchain's `llvm-objcopy`, and compresses another. The first build of one CPU took under a minute on the VM, and both CPUs with their tests two and a half minutes with x86_64 built before.

| | x86_64 | aarch64 |
|---|---|---|
| As linked, with debug information | 153.0 MB | 152.9 MB |
| Stripped | 58.8 MB (58 776 096 bytes) | 56.8 MB (56 822 304) |
| Stripped and gzipped | 22.8 MB (22 825 686) | 22.1 MB (22 119 142) |
| Run | on the playground, with its tests | nowhere: there is no such machine here. `file` says "ELF 64-bit LSB executable, ARM aarch64, statically linked" |

**Where the size is.** Of the 58.8 MB, 35.4 MiB are constant data and 15.2 MiB code. One symbol, `icudt76_dat`, is 32.4 MiB: the data of ICU, which Foundation brings for dates, numbers and languages. By owner, roughly: ICU 34.8 MiB, Foundation and CoreFoundation 7.8, the standard library and runtime 4.8, SwiftTerm 3.8, Hangar's own code 0.2.

- **`-Osize`** made it 58.4 MB: it reaches only what is compiled here, and the SDK's libraries come as they are.
- **`FoundationEssentials` alone is no way out today:** 46 files of SwiftTerm's core import Foundation, and nine use its regular expressions, locks, threads or timers. A smaller program needs SwiftTerm's core off full Foundation first.
- **So the size stays.** A file of 23 MB is copied once per version (#62).

**The tests' build.** The static Linux SDK has no testing library, so Swift Testing comes as a package, at the toolchain's release. As a package it does not build against musl as it is, at any release that was looked at (6.3.3, 6.4.0 to 6.4.3, `main`). What it took, all of it in the package and its script:

- **Two headers the SDK does not have**, in `Shims/`: `linux/fs.h`, for one constant, and `execinfo.h`, with a `backtrace` that finds no frames.
- **Three parts of Swift Testing left out**, by its own switches: exit tests and process spawning, which do not compile under musl, and the interop with XCTest, which needs a library only a toolchain has. An empty library of that name is on the linker's path, because the manifest of 6.4 links it either way.
- **SwiftPM's own build system** (`--build-system native`): the newer one links a test target as a library to load, which a static program cannot.
- **A written-out entry point**, `Tests/XCTMain.swift`: the one SwiftPM generates comes with a list of XCTest cases that imports XCTest, which the SDK has not.

What comes out is one static program, `hangar-session-tests`, which finds its tests itself.

**What macOS and Linux do differently is asked in one place**, `Relay/Process/Platform/`. The rest of `Relay/` has no `#if` and names no system's module: it imports Foundation, which brings the C library on both. Each system's answers are in files of their own, each a `nonisolated extension` of `Platform`.

| Asked of `Platform` | macOS | Linux |
|---|---|---|
| `read`, `write`, `close`, `bind`, `listen` | The system's calls. They are asked for here because types in `Relay/` have methods of those names | The same |
| `connect` | The system's call: a local socket takes a connection at once or refuses it | With the socket set not to block for the call: a full queue fails at once with `EAGAIN`, where the call would wait |
| `accept` | `accept` | `accept4` with `SOCK_CLOEXEC` |
| `makeStreamSocket` | `socket` | The same with `SOCK_CLOEXEC` |
| `emptyAddress` | With `sun_len` | Without |
| `peer(of:)` | `LOCAL_PEERPID` and `getpeereid` | `SO_PEERCRED`, and a look at the connection: at its end with nothing before it, nobody is named |
| `checkSomethingListens(at:)` | Connects and closes at once | Points a datagram socket at the path, and connects to nothing (below) |
| `keepWritesFromRaisingSIGPIPE` | `F_SETNOSIGPIPE` on the descriptor | The whole process ignores SIGPIPE |
| `name(_:asUnused:)` | `renamex_np` with `RENAME_EXCL` | `link`, then `unlink` of the first name: musl 1.2.5 has no `renameat2` |
| `birth(of:)` | `proc_pidinfo`: the user, and the start in microseconds | `/proc/<pid>/stat`, field 22, counted from behind the name's last bracket: the start in clock ticks. The user from `stat` of `/proc/<pid>` |
| `spawnSession` | `POSIX_SPAWN_CLOEXEC_DEFAULT` and `addinherit_np` | Every descriptor of `start` marked close-on-exec first (`/proc/self/fd`), but the one the session gets: musl has neither `close_range` nor `addclosefrom_np` |
| `sessionFolder` | `<user's temporary folder>hangar` | `/tmp/hangar-<uid>` |
| `userTemporaryFolder` | `confstr(_CS_DARWIN_USER_TEMP_DIR)`, for the app | — |
| `cleanersTakeSockets`, `holdAgainstCleaners` | No, and nothing to hold | Yes, and a shared `flock` on the folder |

Beside them, without an `#if`: `ProcessBirth`, the user and one number that is only compared, which `SessionProcessMark` keeps; `SessionFolder`; `FolderHold`, which owns the lock's descriptor; and `SessionSocket.folder(of:)`, in place of `NSString`'s, which does not bridge on Linux.

**`DescriptorWatch` says when a descriptor can be read or written**, in place of `FileHandle`'s two handlers, for the transport, the listener and `start`'s wait for `ready`.

- **On macOS it is `FileHandle`**, as before, call for call.
- **On Linux it is a dispatch source on the descriptor itself**, on the system's queue, with no queue of ours, as `SignalStream` has it. Foundation's `FileHandle` there watches a duplicate of the descriptor, made with `dup`, without close-on-exec (`FileHandle.swift` 142 at `swift-6.4.2-RELEASE`; seen in a toy program, where setting a handler added one descriptor without the flag). A shell started while a handler is set would hold the listening socket and the window's connection.
- **It is for pipes and sockets.** The system refuses to watch a device such as the null device (`epoll` answers `EPERM`), and Dispatch then never calls. `connect` is the one place that may be handed one, on its standard input: `connect <session> < /dev/null` passed the session's `hello` on and then stayed for good, holding the session's window. `connect` now takes a device on its input as an input that has ended (`SessionProcess.endedIfADevice`), which is what macOS made of the null device before. A terminal is refused earlier, and a regular file is read to its end.
- **Closing waits for the sources.** A descriptor must not be closed under a source that watches it, so `close()` cancels the sources and the last cancel handler closes. The transport's own flags keep a late call from reading.
- **A test holds it:** a session runs `/bin/ls` in `/dev/fd`, which lists what it was started with. On Linux that is 0 to 3: the pty, and the folder `ls` reads.
- **macOS has the same leak, and keeps it for now (#102).** The same test lists 0 to 7 there, where `ls` alone lists 0 to 5. `lsof` of a `cat` in a session shows two of the session's unix sockets, on descriptors 4 and 7: Apple's `FileHandle` watches duplicates too. While a program started in a tab outlives its session, the socket still takes connections that nobody serves, and the app does not read the end of its connection. The test marks it as a known issue on macOS, and fails once it is fixed.

**Signals.** A dispatch signal source sees a signal that is ignored, on Linux as on macOS, but only once it watches, which is a moment after it was made: a signal sent right after `activate()` was dropped, two sent 300 ms later arrived. `SignalStream.of` is `async` now and returns once every source has said that it watches (`setRegistrationHandler`), so a session never says `ready` before it can be told to end. The fallback, one thread with `sigwait`, was not needed.

**Asking whether a session listens.** `start` on a socket in use has to find that out and leave the session alone. macOS is asked by connecting and closing at once (§12.6). On Linux that ended the session that listened, three test runs of four: the session accepted the connection before it was closed, served it as a window, and with no shell and that window gone it was done. A session with a shell would have lost its window instead. So Linux connects a datagram socket to the path: the system answers "wrong kind of socket" when a socket is alive there and "refused" when only its file is left, and no connection is made. Five `start`s in a row on a name in use left the session untouched. The race is the same on macOS in principle, and was not seen there: a connection counts as a window from the moment it is accepted, not from its `hello`.

**Where named sessions are, and what keeps them there.** `/tmp/hangar-<uid>/`, one fixed place whatever the login looks like, as tmux has it, so that the `start` of one login and the `connect` of another agree. `$XDG_RUNTIME_DIR` is not always set for a command through ssh, and belongs to logind.

- **Another user can make the folder first.** A session refuses a folder that is not its user's alone (§12.6), and `connect` refuses a session of another user, with status 77. With the sticky bit on `/tmp` nobody else can remove the folder once it is ours.
- **The lock is taken again when it is missing.** A folder that could not be opened or locked is said in the log, once, and each later look at the socket tries again. A listener that is let go of without being closed lets go of its hold too (`FolderHold`).
- **The cleaner.** `systemd-tmpfiles` removes from `/tmp` what was not touched for ten days (`q /tmp 1777 root root 10d` on the playground). Connecting does not touch a socket's times, and the cleaner's check for sockets in use (`/proc/net/unix`) misses ours, which are bound under another name (§12.6). It leaves a folder alone that somebody holds a lock on (`tmpfiles.d(5)`), so each session holds a shared `flock` on its folder for as long as it listens. Seen with a user line that ages a folder after a second: the socket of a running session stayed, a socket bound the same way in a folder without a lock went with its folder, and the stale socket of a session killed with `kill -9` went on the next run. The lock holds where the cleaner meets the folder as a subfolder, which is how the system's line meets it. A line that names the session's folder itself empties it, lock or not. `restoreIfLost` is still there for every other cleaner.
- **Logout.** With every connection to the playground closed for more than two minutes, `Linger=no`, and `KillUserProcesses` at its default, a session and its bash ran on, and the next window was painted and typed into the same shell. logind kept the login the session was started from, as `closing`, because its scope still had processes, and `/run/user/1000` was the same folder. So lingering is not what keeps a session, and #16's sentence on it does not hold. Where an administrator set `KillUserProcesses=yes`, sessions end at logout as tmux's do: starting a session in a scope of the user's systemd would outlive that, as herdr does (`platform/systemd.rs` 1–4 at `d214843`), and is not built.
- **A restart** empties `/tmp` and ends the sessions.

**The log** (`HangarSession/SessionLog+Program.swift`, the one `#if` outside `Platform/`). On macOS the system's log, as before. On Linux the system's log too, with `vsyslog` under the name `hangar-session` and the process id: `journalctl -t hangar-session`, which the user may read. The same line goes to standard error when that is a terminal, for `serve` by hand, and not otherwise: `connect`'s standard error travels back through ssh, and is for what went wrong with the command. Dispatch writes to the system's log as well, under the same name: "Failed to set thread priority for worker thread", once for each thread it starts, four lines in ten when this was built. The program tells it to keep quiet (`LIBDISPATCH_LOG=NO`, unless the variable is set).

**The command line.** `<socket>` became `<session>`: the absolute path of a socket, as the app passes it, or a name, which stands for the socket of that name in the sessions' folder (`SessionFolder`).

- **A name** is 1 to 64 of `A–Z a–z 0–9 . _ -`, not starting with a dot: a UUID is one, and none needs quoting in a command through ssh.
- **`HANGAR_SESSION_FOLDER`** names another folder, by an absolute path: for tests and for trying things out.
- **The name is made a path when the command line is read**, and everything after that has a path. `start` hands `serve` the path.
- **On macOS** a name is in the release build's folder. Nothing asks by name there yet.
- **Status 77 (`EX_NOPERM`)** is new: `connect` to what another user listens on.
- **Status 75 (`EX_TEMPFAIL`)** has a second meaning: `connect` to a session that is there and does not answer.

**What Linux does differently, and what was done about it.**

- **A peer that closed with something of ours unread** is told as `ECONNRESET`, on the read and on a write, where macOS gives a plain end. The transport takes it as the peer's end, with a notice: what the peer sent before is read first. It happens whenever a window goes while its session prints.
- **A connection closed before it is accepted** stays in the queue and is handed out, and `SO_PEERCRED` still answers for it. `Platform.peer` looks at the connection as well.
- **A socket's path** holds 107 bytes, not 103.
- **A full queue would make `connect` wait** where macOS refuses: with a session stopped by SIGSTOP, nine connections were taken at once and the tenth was not. So Linux connects without blocking, and the tenth fails at once as `SessionSocketError.noAnswer`: `hangar-session connect` then says "the session on … does not answer" and ends with 75, after a millisecond. `start` on such a session says "a session listens there already" at once, as before.
- **Code on the main actor runs on Dispatch's threads**, which block most signals. A program started with Foundation's `Process` inherits that mask and never takes SIGTERM. The session side starts nothing that way: `start` sets an empty mask for the session, and SwiftTerm resets mask and signals before the shell (`Pty.swift` 113–131). The tests end what they start by closing a pipe, or with SIGKILL.
- **The emulator's identity** is `SwiftTerm+6d86d9f71f35:`, as on the Mac: a fingerprint can be compared between a Mac window and a Linux session.
- **glibc is not written for.** The build that ships and is tested is musl's. glibc declares a few constants another way, the kinds of a socket and the resource limits as cases of an enum, and a build against it would need those read differently in `Platform/`.

**The tests.** The session side's tests take two folders whole, `HangarTests/Terminal/Relay/` and `HangarTests/Support/Relay/`, so nothing in either names a type of the app. What moved for that: the shared helpers without an app type, `SessionToolTests` to `HangarTests/Terminal/` (it plays the window with `SessionClient`), and the sandbox's launcher into a file of its own. New on both systems: `SessionProgramTests`, the real program with a window played by hand, by path and by name; `SessionFolderTests`, `SessionProcessMarkTests`, `PlatformTests`. What a test asks a system in its own way is in `SystemByHand`.

- **They run** as `HANGAR_SESSION_TOOL=$PWD/hangar-session ./hangar-session-tests --testing-library swift-testing` on the machine: 483 tests in 38 suites, in parallel, in eleven seconds on two CPUs, every run since the two points below were settled.
- **They do not assume who adopts a session.** A session is "not the test's child, and leads its own session": in a container the first process is not always what adopts and asks about an orphan, and one that ended and still has its number counts as gone.
- **Two tests assumed a timing** that held on the Mac: an end that closes right after its peer sent was expected to have received nothing. On Linux the bytes can be there first. They now accept what had arrived by the close.
- **No timeout needed to change.**

**Seen on the playground**, by hand through ssh, with a script in place of a window (`HangarSessionPackage/Tools/window.py`, which runs `ssh -T playground hangar-session connect <name>`; the cases are X-127 to X-142 in `docs/manual-tests.md`):

- **`start a1`** printed a pid and returned in about 10 ms. The folder was `0700`, the socket `0600`. The session's parent was 1, its session id its own, no terminal. Its descriptors: `/dev/null` three times, the socket, the folder, and Dispatch's own. Nothing of ssh's.
- **A window** got both `hello`s, started `/bin/bash`, and read `hi` and `/dev/pts/3`. bash held the pty and its own 255, nothing else.
- **The window left without a word:** the session and bash ran on, and the journal said so. **The next window** was told the same shell, painted (7127 bytes), and the same bash answered.
- **A second window** while one was connected: the first read `CLOSE` `replaced`, and its `connect` ended with 0.
- **The socket's file, deleted,** was back 0.2 s after SIGUSR1, and by itself after 19 s.
- **SIGTERM** with a window connected: `CLOSE` `terminated`, and no session, no bash, no socket.
- **`kill -9`:** the file stayed, bash was gone, `connect` ended with 69, and `start` listened there again.
- **Claude Code** in a session's bash, logged out: its first screen came through, with `program_status` `blocked` for `claude-code`. A new window's paint (9560 bytes) showed that screen and carried the status. Two Ctrl-C quit it, and `program_status` came empty.
- **ssh:** with a terminal, `connect` printed the usage and ended with 64. With the program renamed away: 127.
- **`connect a1 < /dev/null`** to a session that listens ended at once with 0. The build before the fix passed 123 bytes on and stayed until it was killed. macOS ends at once too.
- **A session stopped with SIGSTOP and nine connections waiting:** `connect` ended with 75 after a millisecond, and `start` with 69.
- **Twenty sessions with bash at a prompt:** 30.8 to 36.1 MB resident each, 32.4 MB in the middle. About 12 MB of that is the program's own pages, shared between them: the share of one was 20.9 MB, and the machine's used memory rose by 25 MB a session, bash included. #22's toy measured 28 MB.

**Left for later.**

- **#16:** running `start` and `connect` through ssh from the app, telling 127 and ssh's own failures from 69 and 77, `hangar-session end <name>`, a `version` command, and correcting the sentence on lingering.
- **#17:** a session with a window does not look at its socket. Over ssh a connection can die silently, and the next `connect` then depends on the file being there.
- **#102:** the descriptors a shell inherits on macOS.
- **#17:** a connection counts as a window when it is accepted. Counting it from its `hello`, and asking whether a session listens in Linux's way on both systems, would take the race out of that question on macOS too.
- **Not built:** a session in a systemd scope of its own; a smaller program; aarch64 run on a real machine.

### 12.9 Remote workspaces, as built (#16)

Built on 2026-12-05. A workspace can be on a machine from `remotes.json` (#15), and every tab in it is a session there: the `hangar-session` of §12.8, run by name through the system's `ssh`, with the protocol of §12.4 on `ssh`'s standard input and output. The tab is the same `RelayedShell` on the same `SessionClient` as a tab on the relay on this Mac. Only the launcher differs, and what a silent end of the connection means.

```
launch ── ssh ──► hangar-session start <name> ──► hangar-session serve (stays)
   └───── ssh ──► hangar-session connect <name> ──► socket ◄─┘
            ▲ frames on ssh's stdin and stdout
```

**ssh** (`Hangar/Terminal/Remote/`). `SSHRunning` is the service, with `SystemSSH` (`/usr/bin/ssh`, an argument list, no shell) and `FakeSSH`. `SSHCommandLine` makes every argument list and is what hands a `RemoteDestination`'s text to `ssh`, behind `--`:

```
common:   -S P -o BatchMode=yes -o ConnectTimeout=10 -o ClearAllForwardings=yes
          -o RemoteCommand=none -o SessionType=default -o StdinNull=no
          -o ForkAfterAuthentication=no -T -a -x -e none
open:     common -o ControlMaster=auto -o ControlPersist=600 -- <destination> true
start:    common -o ControlMaster=no -- <destination> hangar-session start <name>
connect:  common -o ControlMaster=no -- <destination> hangar-session connect <name>
end:      common -o ControlMaster=no -- <destination> hangar-session end <name>
close:    -S P -O exit -- <destination>
check:    -S P -O check -- <destination>
log in:   /usr/bin/ssh -S 'P' -o ControlMaster=auto -o ControlPersist=600
          -o ClearAllForwardings=yes -o RemoteCommand=none -o SessionType=default
          -o StdinNull=no -o ForkAfterAuthentication=no -a -x -- '<destination>' true
```

- **One connection per machine,** as herdr has it. Only `open` makes it; the others ride it and fall back to a connection of their own.
- **The connection is a service of its own** (`RemoteConnecting`, with `SSHConnections` over `SSHRunning` and a fake): a connection is a machine's and not a tab's. The launcher asks it before anything is run for a tab, and the list of machines has it end one and hand out the login line. `SSHConnection` is its gate for one machine: the first tab has a try made, and every other tab of the machine waits for that one try.
  - **Nothing is believed for longer than a try.** `ssh` ends a master nothing used for ten minutes. So a try first asks `check`, which touches the socket on this Mac alone, and runs `open` only when the master is gone.
  - **A try that fails ends nobody's connection.** `ssh` that fails by itself has unlinked a stale socket already, and `-O exit` then would end a master other tabs ride: a password-only machine with ten tabs, where the eleventh falls back to a connection of its own and fails. Only an `open` that had to be cut short at its limit is followed by `close`.
  - **A connection whose network died is still there to `check`,** which asks the master on this Mac. So whatever rode it and got no answer says so (`doubt`: a command that was cut short at its limit, `ssh` failing by itself, a `hello` that did not come in time), and the next try skips `check` and runs `open`, through the master. A dead one does not answer, `open` is cut short at 30 seconds, and that is what ends the master. A 255 from that `open` still ends nothing.
  - **A connection that is given up while it is being made** is ended the moment it is there, and not left for ten minutes, unless it is asked for again before that: there is one gate for a socket, which stays in the service's table.
- **What a person's config sets for a tunnel is undone:** `SessionType`, `StdinNull` and `ForkAfterAuthentication` survive the command line otherwise (`ssh -G`), and would have `open` never return or `connect` read the end of its input at once.
- **The control path** `P` is `<the user's temporary folder>hangar-ssh/<16 hex digits>`, the digits from SHA-256 over the machine's name, a NUL and its destination: `ssh` uses a master it finds at the path whatever destination it is given, so a changed destination must be another path. 76 bytes on a Mac; `ssh` binds 17 more while it sets up, and an address holds 103. Past 86, the folder is `/tmp/hangar-ssh-<uid>`. The folder has to be the person's alone (0700), or no `ssh` is run.
- **Nothing is ever asked in the background** (`BatchMode=yes`). "Log In…" on a machine's header enters the login line in a tab on this Mac, where `ssh` asks, and the master it leaves is the one the tabs ride. No sheet: that would need an askpass helper.
- **Host keys** are checked as the person has `ssh` check them.

**The session's name** on a machine is `<build folder>-<UUID>`, such as `hangar-debug-8F3A…`: one folder serves every build there (§12.8), and the prefix tells the builds apart. It is letters, digits and dashes, so the line the machine's shell reads needs no quoting.

**What the statuses mean** (`RemoteStatus`, with `SessionExitStatus` on the session side). Only the status decides. `ssh`'s standard error is read for one thing: its last line is quoted as why the machine was not reached.

| Ended with | `start` | `connect`, before the session's `hello` |
|---|---|---|
| 0 | the session listens | the connection ended before the session spoke: lost, not gone |
| 64 | the program is too old | the program is too old |
| 69 | could not listen | no session listens: gone, the one status that says so |
| 70, 71 | could not be started | 71: something is there that cannot be connected to |
| 73 | a session of that name listens already: connect | |
| 75 | did not listen in time | does not answer |
| 77 | | another user's |
| 126, 127 | the machine's shell cannot run the program, or did not find it | the same |
| 255, a signal, no end in time | the machine was not reached | the same |

After `hello`, a `connect` that ended with 0 had a session that ended, and anything else is a connection that was lost. So a session is gone in two cases, and in both the machine answered: no session listens there (69), or the session spoke and then ended. 0 before `hello` says neither: `connect` ends so when its own input ends, and so does whatever a machine runs in its place (`ForceCommand`). The plan had it as gone; the review changed that. The tool changed for this: `end <name>` is new, a session that listens already is 73 where it was 69, and `connect` to something that cannot be connected to is 71 where it was 69.

**Losses.** Three more beside §12.6's, none of which ever has a new session started: `couldNotReach` (the machine or the program there, for a session from before), `connectionLost`, `noAnswer`. The client's listener cannot tell them from the bytes: a pipe that ends says nothing of why. So whoever started the program that carries a connection is asked (`SessionClient.connect(…silentEnd:)`), and the remote launcher answers from `ssh`'s end, which it waits for up to two seconds. `hello` has 30 seconds over `ssh`, and a session that says none is `noAnswer`, not `protocolError`: closing the tab must not end a healthy session behind a slow link.

- **A new session takes a tab's place** only when the machine answered and the session is not there, or the session ended (`SessionLoss.saysTheSessionIsGone`).
- **Reconnect** (the tab's command, and the header's for every tab of a machine) connects again to a session that may run, and starts anew what could not be started. Nothing is retried by itself.
- **Closing** ends the session through the protocol where the tab speaks to it, and otherwise asks the machine with `end`, without waiting. A machine that is not reached keeps the session.

**The shell is chosen on the machine** (`HostShell`, in `Relay/`). `ShellStart`'s four fields are optional on the wire now, with `terminal_environment` beside them, and a session that can choose names `host-shell-1` in its `hello`. A window on another machine sends only what its terminal is to a program. The session starts `$SHELL` when that can be run, else the account's shell (`getpwuid_r`), else `/bin/sh`, as a login shell, in the home folder, with its own environment less `LIBDISPATCH_LOG`, every `SSH_*`, `PWD`, `OLDPWD`, `SHLVL` and `_`. The version of the protocol stays 1: a start that says all four is the same bytes as before. A client that needs the feature loses a session without it as "the program is older".

**What this Mac is never asked.** A remote session reports that machine's process ids, which name other processes here. `TabShell.localProcesses` is `nil` for a shell that is not on this Mac, and it is the only thing `ProcessInspector` is handed: no program name, no foreground program, no directory. The close question says "a program on the remote machine" when the session reports that something has the terminal's foreground. No Claude Code session is looked up, kept or brought back in such a tab (#20), and no directory recorded (#18).

**The state.** `Workspace.machine` is the machine's name, `nil` for this Mac, set when the workspace is made. `WorkspacesState.host(of:)` works out a `WorkspaceHost` from the list each time: this Mac, a machine, or unavailable (switched off, or not listed). `tabsReduce` is handed it. Effects say where a session is, every time (`startSession(_, _, on:)`, `rejoinSession`, `endSessionNow`, each with a `SessionPlace`: this Mac, or a machine as a value, never a text). Nothing in the app takes "this Mac" for granted: no parameter has it as a default, and a host that cannot be worked on has no place at all. What a tab on another machine cannot do yet is named on the host (`knowsTabDirectories`, `tracksClaudeSessions`), so that #18 and #20 each find their own places.

- **`remotesReduce`** returns the machines that went and came. For one that went, every tab is parked (it lets go of its session and waits as a tab that is finding its session), and the shared connection is ended. For one that came, the tabs are connected. A changed destination is both.
- **The layout** keeps the machine's name with the workspace and with each session, never a destination. A layout with a workspace on a machine is version 2, which an older Hangar leaves alone; any other stays version 1.
- **The sidebar** is grouped by machine once one is offered or a workspace in sight is on one (`sidebarSections`). `reorderable(collectionID:)` lets a row be dropped into another section, so the reducer refuses a move into another machine's group.

**Seen on the machines** (the QA VM to the playground, OpenSSH 10.5p1 on the Mac):

- `open` returns at once with 0 and leaves the master in the background, with its output in files.
- Five `start`s at once over one fresh master: all 0.
- Twelve commands at once: ten ride the master, and two say "Session open refused by peer" and make connections of their own (`MaxSessions` 10), which works with keys.
- A workspace made from the header had a prompt on the playground within about two seconds, and `echo $0 $TERM $TERM_PROGRAM` there said `-bash xterm-256color Hangar`: one socket `hangar-debug-<UUID>` on the playground, one master on the Mac.
- `window.py` with a `start` that names no program: `-bash /bin/bash xterm-256color /home/claude`, no `SSH_*` variable, `LIBDISPATCH_LOG` empty, `~/.local/bin` first on `PATH`.
- Through `ssh`: `end` of a session that is gone 69, a program that is not there 127, `end` asked of the #101 build 64, `-O exit` twice 0 and then 255, `192.0.2.1` 255 with "Network is unreachable".

**Left for later.**

- **#17:** retries with backoff and at wake, keepalives, a machine's state on its header, replace at `hello` (today `end` and a second window take a session's window when they connect), a second master past `MaxSessions`.
- **#60:** the session reports program, directory and Claude session; `Platform` reads `/proc`.
- **#18, #19, #20:** folders, naming what runs and sessions left behind, Claude Code on a machine.
- **Not built:** a passphrase sheet, collapsible sections, moving a workspace between machines, a `version` and a `list` command.
- **A session with no shell can be rejoined:** quit between `start` returning and the window's `start` arriving, and relaunch within the session's half minute of waiting for a window. The tab then attaches to a blank terminal (#17).
- **Known sharp edge:** a remote shell's start-up file that prints for a command through `ssh` puts bytes in front of the protocol, as it breaks `scp` and `rsync`. The tab then says that its session cannot be spoken to.

### 12.10 One daemon, as built (#79)

Since 0.4.1 the sessions on this Mac are started by one daemon that the system keeps, and both the daemon and every session are Hangar's own program. It was measured first, in a spike on the QA VM on 2026-12-06 (macOS 27.2, 26B123, arm64, SIP off), with a test app whose launch agents were registered through `SMAppService`; the report is `79-spike.md` beside the plans, with its sources in `~/work/spikes/79/`. What is said here as measured comes from that report, or was seen with the built app on the same VM, where it says so.

**Why.** Two things were wrong with a session that the app starts (§12.6, §12.7):

- **macOS counts it as the app.** Force Quit, the Dock's "Stop Running in Background" and the Background App Activity switch end every session.
- **Its programs lose Hangar's privacy permissions when Hangar quits.** While the app runs, the app is the process responsible for a session. Once it has quit, every process in the session is responsible for itself, the ones that run already and the new ones, and a launch of the app does not take them back. Local Network is granted to an app: a program that is not Apple's then gets `No route to host` (errno 65) in 0 ms on the local network, in a session that worked a minute before. Apple's own `/usr/bin/ssh` and `curl` are let through, which is why this looked like "plain ssh fails, curl works": the same `ssh` re-signed, as one from Homebrew is, fails with and without `ConnectTimeout`, and a blocking `connect` fails as a non-blocking one does.

**What decides the identity.** Measured with a daemon in three forms, each with and without a per-session process under it:

| The daemon is | Local Network | Apple Events |
|---|---|---|
| the app's own program, `Contents/MacOS/<App>`, started with an argument | **the app's grant applies**, through quit, launch, Force Quit, `kill -9`, a crash and an update of the app; turning the app's switch off denies the sessions | the app's grant applies |
| a helper in `Contents/MacOS`, signed with the app's identifier, ad hoc and with a Developer ID | **its own prompt and its own grant**, keyed by identifier and path, listed in Settings under the helper's name; denied until then | the app's grant applies: tccd takes any program in the bundle for the app |
| a helper with an identifier of its own | its own prompt, with the system's text | the app's grant applies |

So a session on a Mac cannot be `hangar-session`: it has to be the file `Contents/MacOS/Hangar`.

**The shape.**

```
launchd (gui/<uid>) ── com.secfolder.Hangar[.debug].daemon
   └─ Hangar daemon                        Contents/MacOS/Hangar, no AppKit
        │  listens on <temp>/hangar[-debug]/daemon
        └─ Hangar session serve <socket> --ready-fd N    one for each tab, its own session, disclaimed
              └─ shell ─ programs                         responsible process: the session

Hangar.app ── "start" ──────────► daemon     one line of JSON each way
           ── session protocol ──► session    the session's own socket, as since #57
```

- **One program, three things** (`HangarMain`, `ProgramMode`). The program, `Contents/MacOS/Hangar`, is a stub that only calls `HangarMain.main()` (`HangarProgram/main.swift`); all of Hangar's code is in the framework `HangarKit`, in `Contents/Frameworks` (below, under "The Local Network question", why). The first argument decides before anything of the app exists: `daemon`, `session <command>`, `agent status|unregister`, or the app. A mode never makes an application object, which two tests hold: for the daemon and for a session that serves a window, the system has no running application of that process. The spike's daemon that checked in with AppKit as herdr's holders do (`platform/macos_appkit.rs` at `f3add5c`) was taken by LaunchServices for the running app: `open` of the app then failed with error -600.
- **`Hangar session`** is `SessionProcess.run` with the word `session` where a program's name is: `start`, `serve`, `connect` and `end`, as `hangar-session` has them (`SessionProgram`).
- **A session per tab stays.** A pty the daemon owned itself ended with every end of the daemon: a crash, a restart, an update, the switch, an unregistration. A session process lived through all of them.
- **The daemon only starts sessions.** It keeps no list, never ends one and never speaks to one. The app connects to each session's socket, finds it again by the layout, and ends it by its process, as before. So a daemon that is gone takes nothing with it.

**Answering for itself.** The daemon starts each session with the private `responsibility_spawnattrs_setdisclaim`, looked up by name (`Platform+DarwinResponsibility.swift`), as herdr starts its holders (`platform/macos_responsibility.rs` at `f3add5c`). The session is then its own responsible process, and everything in its shell has the session. Without it a session's programs have the daemon, which is the same program, so nothing differs while the daemon lives: but when the daemon was gone, the spike's programs under a session that had not disclaimed became their own and lost Local Network, and those under one that had kept it. Programs never disclaim. A system without the call starts the session all the same, and the daemon's log says so. Seen with the built app: the daemon's responsible process is itself, a session's is itself, and a shell's is its session.

**The launch agent.** `LaunchAgents/com.secfolder.Hangar.daemon.plist` and `….debug.daemon.plist`, of which a build carries its own in `Contents/Library/LaunchAgents`:

| Key | Value | Why |
|---|---|---|
| `Label` | the bundle identifier with `.daemon` | a debug and a release build each have a daemon, as each has its sessions and its grants |
| `BundleProgram` | `Contents/MacOS/Hangar` | the app's own program, relative to the bundle |
| `ProgramArguments` | `Hangar`, `daemon` | `ps` shows these, not the path |
| `AssociatedBundleIdentifiers` | the bundle identifier | the row in Settings is the app's |
| `RunAtLoad` | true | it runs from login, idle |
| `KeepAlive` | `SuccessfulExit` false | started again after any exit that is not 0, and the daemon never exits with 0 |
| `ProcessType` | `Interactive` | not throttled as a background job |
| `AbandonProcessGroup` | true | what it started is left alone when it ends |

- **Registering** (`SMAppService.agent(plistName:).register()`) needed no password and no approval on the VM, from a build folder as from `/Applications`, signed ad hoc or with a Developer ID. The status was `notFound` before the first registration and `enabled` right after. With the built app the daemon listened 40 ms after the registration, and the first tab had its session 290 ms after it opened.
- **What the person sees:** one notification the first time, "App Background Activity: “Hangar” can run in the background", and one row for Hangar under System Settings ▸ General ▸ Login Items & Extensions ▸ Background App Activity, with a switch. No Dock tile and no dot while only the daemon and sessions run, so nothing offers "Stop Running in Background".
- **The switch off:** the status becomes `requiresApproval`, launchd sends the daemon SIGTERM and removes the service. Sessions run on, with parent 1. The switch on starts the daemon again. `unregister()` does the same and leaves `notRegistered`.
- **It is registered when a session is first asked for**, never at launch, so whoever uses no sessions gets no agent and no notification. The app never unregisters it: `Hangar agent unregister` does, and `Hangar agent status` prints where it stands.
- **Reading the status** costs next to nothing: the whole of `Hangar agent status` took 22 ms. So the app reads it on the main actor, each time a session is asked for and each time its window comes to the front.

**What a session lives through**, measured in the spike with the daemon as the app's own program. "Lives" means the same pid, and Local Network still allowed.

| Event | The daemon | A session |
|---|---|---|
| Quit, `kill -9`, a crash of the app | lives | lives |
| Force Quit window | lives: no signal reached it | lives |
| The Background App Activity switch off, `unregister()` | SIGTERM, and the service is removed | lives, parent 1 |
| `kill -9` of the daemon | started again by launchd | lives |
| The app's bundle replaced | runs on from the deleted file | lives; the daemon could not start a session from its own gone path, which is why sessions are started from the bundle's path as a path |
| Logout | not tested | not tested |

Each launch agent has a coalition of its own, unlike a session the app starts.

**The daemon** (`SessionDaemon`). It changes to the root folder, ignores SIGPIPE, SIGHUP and SIGCHLD, so that a session that ended leaves nothing with it, watches SIGTERM and SIGUSR1, and listens on `<temp>/hangar[-debug]/daemon` with the listener a session has (`SessionListener`): the folder is the person's alone, the socket is `0600`, and a connection of another user is refused. A connection carries one line of JSON each way, at most 4096 bytes, sent within five seconds, and each is answered in a task of its own.

| Asked | Answered | What it does |
|---|---|---|
| `{"ask":"hello"}` | `{"daemon":1,"build":"…","pid":N,"executable":"…","disclaims":true}` | nothing else |
| `{"ask":"start","socket":"<absolute path>"}` | `{"status":0,"pid":N}`, or `{"status":S,"message":"…"}` with a number of `SessionExitStatus` | `SessionStarter.start` with Hangar's program at the path the daemon had when it started |
| `{"ask":"restart"}` | `{"status":0}` | stops listening and exits with 75, and launchd starts the program that is in the app now |
| anything else | `{"status":64}` | nothing |

- **What keeps its meaning between versions.** A daemon outlives the app that registered it, and an update replaces the app under it, so two versions meet, both ways round:
  - the line itself, `hello` with `build` and `executable`, and `restart`: with them an app finds out that the daemon is another build, and has it start again;
  - `start` with `socket`, answered with `status` and `pid`: an app that was replaced while it runs asks the daemon of the newer build for its sessions;
  - `session serve <socket> --ready-fd N` and the one line a session says on that descriptor (`SessionCommand`, `SessionReadiness`): a daemon that still runs the older program starts the program that is at the path now.

  A field that is not known is skipped. An `ask` that is not known is answered with 64, after which the app starts that session itself and looks at the daemon again.
- **A request names a socket and nothing else.** What is started is always Hangar. Any process of the same user can ask, and so can run a program with Hangar's grants: the socket's folder and the peer's user are checked, the peer's code signature is not.
- **It exits with** 143 at SIGTERM, 75 when asked to restart, 73 when a daemon listens on its socket already, 69 when it cannot listen. `daemon --socket <path>` is a daemon on a socket of its own, for tests and by hand.
- **Its socket's file** can be deleted under it, by a cleaner or the person. It looks once a minute, and at SIGUSR1, and makes the socket again, as a session does.
- **A session that cannot be started answering for itself** is started once more without (`Platform.spawnSession`), and the daemon's log says so: `disclaims` in `hello` only says that the system has the call.

**A connection that goes before it is served.** Found by the tests, on a busy run: whoever asked the daemon gave up and closed, between the daemon's `accept` and its first write. macOS refuses to turn SIGPIPE off on a socket whose other end is closed (`fcntl(F_SETNOSIGPIPE)` gives `EINVAL`), so that write raised the signal. The daemon and a session ignore it; the app with its window does not, and it holds the other end of every such connection. So a socket is told when it is made (`SO_NOSIGPIPE` in `Platform.makeStreamSocket`), and a connection that is accepted has it from the socket that listens: measured, the option is inherited.

**Which build.** The daemon outlives the app, and an update replaces the files under it. `hello` carries the identity of the program's file (`ProgramBuild`): device, inode, size and time of writing, and the same of the framework's (`Contents/Frameworks/HangarKit.framework/HangarKit`), where the code is: the program is a stub that can stay the same file from one build to the next. It is read when a process starts. A Mach-O UUID would not do: the program's is the same in every build.

**How the app decides** (`DaemonReadiness`, which carries out what the table in `DaemonRoute` names, and nothing else), when a session is asked for and the daemon is not known to be ready:

| The agent | The daemon's `hello` | Next |
|---|---|---|
| not registered | | register, and ask the daemon until it answers, for up to five seconds |
| turned off by the person, or refused by the system | | the app starts the session itself |
| enabled | this build, from this app's program | use the daemon, and keep that |
| enabled | another build, at this app's path | ask it to restart, once, and wait; after that the app starts sessions itself |
| enabled | a program at another path, whatever its build | ask it to restart, once; then unregister and register this copy's agent, once; then the app starts sessions itself |
| enabled | none, within fifteen seconds of a restart | nothing: launchd is about to start it. The app starts that session itself, and nothing is called trouble |
| enabled | none, found gone after it answered | ask again until launchd's hold is over, ten seconds after it was found gone, and then for up to five seconds more, also when every remedy was tried; then as below |
| enabled | none | ask again for up to five seconds; then `launchctl kickstart -k`, once; then unregister and register, once; then the app starts sessions itself |

- **Each remedy once in the life of the app**: the restart, the kickstart and the registration anew. Waiting is no remedy, and is done every time it is called for. That the daemon is not ready is never kept: the next start looks again, which costs one status read and one connection.
- **A registration the system refused** is kept, so that it is not asked again for every tab, until the person has been back to the window: a look then tells nothing of it, so the warning goes, and the next session asks the system again. It ends as soon as the system has the agent, so it does not come back when the agent is unregistered later. The system refuses in two ways that are the person's: with the agent registered and Hangar turned off (`kSMErrorLaunchDeniedByUser`), and, for an agent it does not have while Hangar is turned off, with code 1 of its domain, "Operation not permitted" (seen on macOS 27.2). The log keeps the system's words for both, and the window offers the switch for both.
- **Looking is not doing.** When the window appears and each time it comes to the front, in a window that has to do with sessions on this Mac, the app looks (and once more when the saved layout is back, in a window whose only sessions on this Mac come from it, with the setting off: it knew of none when it appeared): with the agent enabled it asks `hello`, and may ask a daemon of another build to restart, so that an update's old daemon is replaced before the first new tab. It never registers, registers anew or kickstarts by looking: those wait for a session.
- **A program at another path** is what another copy of the app leaves, and what moving the app leaves: the build's identity is the file's, which a move on the same volume does not change, so such a daemon says it is this build and starts sessions from where the app was. The path decides, not the build. Seen with the built app on the VM: after a `mv` of the app, `SMAppService.status` still said `enabled` from the new place, the daemon ran on and named the old path; asked to restart at the next launch, it was started by launchd from where the app was then, and the next tab's session ran the program there. So the restart was enough, and the registration anew is for a system that does not follow the move.
- **A daemon that is only just starting**, at login or after a crash, is waited for before anything is done: `kickstart -k` would end it, and launchd would then hold it back.
- **The app starting a session itself** is `Hangar session start` (`ProgramSessionStarter`): the same program, disclaimed, but the app's child, so it is the app's to macOS as in §12.7. The window says so while that is the case (below).
- **A daemon that goes while it is asked**, or that answers that it could not start its program at all (status 71, as when nothing is at its path any more), is looked into once more for that session, as the table says: one that is gone is waited for through launchd's hold, and starts the session when it is back. Only a daemon that took the connection and did not answer has that one session started by the app at once: it may have started it all the same, and it is not gone. Starts that waited for their turn meanwhile do not ask it again. A session whose program ran and could not listen is told to the tab: the same program would fail the same way.
- **launchd's hold.** launchd starts a job again no sooner than ten seconds after it last started it (`minimum runtime = 10`): a daemon that ran ten seconds or more was back 0.12 s after a restart, one that had run for a moment after ten seconds, one that got SIGTERM after four seconds after six, one that ran nine seconds after one, however it ended. A `kickstart -k` inside that time made it nineteen. So for fifteen seconds after a restart was asked for, nothing is done about a daemon that does not answer, and a daemon that was found gone is waited for until ten seconds after that, which is never before launchd's own hold is over: the app does not know when launchd last started a daemon, which may have replaced the one the app heard from. Before, a daemon that died young was given five seconds, and was then started by hand and registered anew, which used both remedies up and gave the tab its session fifteen seconds later (QA, 2026-12-06). Seen with the built app on the VM since: a daemon killed one second after it started was back ten seconds after its start, and a tab opened 0.4 s after the kill had its session from it 8.8 s later, with no kickstart.
- **No more than four `start`s at once** (`TaskGate`): a launch brings back every tab in the same moment, and the socket's queue holds eight.
- **Sessions from before #79** are found by their sockets and ended by their processes as they were, `hangar-session` under nobody. They are not moved under the daemon.

**Telling the person** (`DaemonNotice`). While the app starts sessions itself for a reason that stays, a warning is at the bottom of the sidebar of a window that has to do with sessions on this Mac, with why in a popover: background activity is off for Hangar, with a button to Login Items & Extensions, or the agent was refused, the daemon is another build that did not start again, another copy of Hangar has it, or it does not answer. A daemon that is on its way back, after a restart or a loss, brings no warning. The window looks again each time it comes to the front.

**Privacy texts and entitlements.** A question that a program in a session raises names Hangar, and needs a usage text from Hangar's Info.plist: the app brings one for every kind herdr lists (`distribution/macos-Info.plist` 12–28 at `f3add5c`), as `INFOPLIST_KEY_…` build settings, and a release build, which has the hardened runtime, has the entitlements for Apple Events, the camera, contacts, calendars and photos beside audio input.

**The Local Network question.** macOS asks about the local network only when an app looks for services, never when a program merely connects: an app whose rule is undecided was denied without a word. So the first time a session is started, here or on a machine, the app browses for `_ssh._tcp` for three seconds (`BonjourLocalNetworkPrompt`), which raised the question on macOS 27.2 without `NSBonjourServices`. That it did is kept in the user defaults (`localNetworkWasAskedFor`).

- **The gateway of the subnet was exempt** in the spike: it answered whatever the app's switch said. A test needs another host there.
- **The rule is matched by the Mach-O UUID of the app's program**, and `nehelper` keeps one for each bundle identifier: that of the program in the bundle LaunchServices has registered now. Measured on the VM on 2026-12-06 (`79-update-research.md` beside the plans), after QA's X-158 failed:
  - **An update refused every older session.** When the updated app was registered, at its first launch, `nehelper` dropped the old UUID and cached the new one ("Removing UUIDs", "Populating the cache with 1 UUID(s)"). A session started before runs the older program: from then on every program in it that is not Apple's got `No route to host`, the ones running and new ones, with no question, for as long as the session ran (21 minutes watched). `nehelper` said "does not match cached UUIDs" and "allowed by preference" in one breath. The app and new sessions kept access.
  - **The signature plays no part:** ad hoc and Developer ID behaved alike. The rule has no designated requirement.
  - **Nothing the app can do afterwards brings an older session back:** not its Bonjour browse, a restart of the daemon, the switch off and on, or time.
  - **Several copies under one identifier** do the same without an update: `nehelper` caches the UUID of whichever copy LaunchServices returns, and the others' sessions are refused. That is what was seen with the first built app here: a second question at the first connection from a session, and the system's text in place of Hangar's. With one copy registered, neither came again.
- **So the program has one UUID for every build of a bundle identifier** (decided 2026-12-06). A build phase of the `Hangar` target, "Pin the Program's UUID", rewrites `LC_UUID` after linking and before signing (`Scripts/pin-program-uuid.py`): a name-based UUID of the bundle identifier and the kind of processor, in every slice, and the same in the dSYM. An update then changes nothing in what `nehelper` caches, and every pinned copy of an identifier is the same to it.
- **And the program holds no code: it is a stub, and the code is in a framework** (decided 2026-12-06, after a measurement). The system keeps the formats of log lines by the UUID of the image they are in: `logd` writes them to `/var/db/uuidtext` once for a UUID, and reads every later line of that UUID with them. When the program held the code, measured on the VM with two release builds that differed in one log line, both pinned: the first build's line read right, the second's came out as `lic}s and status not registered`, the first build's text at the second's place, and the file under `uuidtext` stayed as it was written for the first. `lldb` and a crash report find a dSYM by UUID the same way: given the second build's dSYM beside the first build's program, `lldb` took it without a word. So:
  - **The program** (`HangarProgram/main.swift`) only calls `HangarMain.main()`. It has no format of a log line, which a test holds, and nothing worth a symbol; it keeps the pinned UUID, which a new Xcode or SDK would otherwise change (the linker hashes the whole file, the tools' versions in it too). Debug and release builds have the same shape: the target makes no `Hangar.debug.dylib` (`ENABLE_DEBUG_DYLIB = NO`).
  - **The code** is the framework `HangarKit`, with a UUID of its own in every build. Measured with two release builds of that shape that differed in one log line: the program's UUID was the same in both, the framework's differed, and each build's line read right, its sender `HangarKit`. A crash report and `lldb` find the framework's dSYM by its own UUID.
  - **The resources** (icon, assets, fonts, themes, sounds) stay in the app's `Resources`, where `Bundle.main` finds them; the framework has none. The packages' frameworks (`HangarRelay`, SwiftTerm) are linked by the program as well as by the framework, only so that the app embeds them: the program uses nothing of theirs.
  - **The phase** fails when a build that makes a dSYM has none, and signs the program ad hoc when the build signs nothing (`CODE_SIGNING_ALLOWED = NO`): the new UUID breaks the linker's signature, and a program without one does not start on Apple silicon. It runs Xcode's `python3`.
  - **Seen with the built app** (debug, ad hoc, the scratch folder, one copy registered), the program a stub: a session whose program ran a probe every five seconds, then an update to a build with another text, moved in at the same path. `dwarfdump --uuid` printed `6F3C07E9-…` for both programs and another UUID for each `HangarKit`. The first session, whose program was gone from the disk, connected in every line (52), the new tab's session in every line (32), and a tab on the old view, where the app answers, connected too. `nehelper` repopulated its cache at the update and logged no mismatch, and the daemon's log lines of both builds read right. Before the stub, the same was seen with the program pinned and the code in `Hangar.debug.dylib`, through two updates, one signed with a Developer ID.
  - **A release build** for this Mac is arm64 alone; its program and its dSYM had the pinned UUID, and the signature was valid. Built for both kinds of processor on request, each slice had the UUID of its kind, in the program and in the dSYM.
  - **Not measured:** an updater such as Sparkle, a Mac with SIP on, and a universal build running on an Intel Mac.

**Seen with the built app** on the VM (debug build, ad hoc, scratch folder, both rules allowed), with a program that is not Apple's connecting to port 22 of another host on the subnet every three seconds from a session tab: connected while the app ran, through twenty seconds with the app quit, and after the launch and the reattach, with the session as its responsible process, the same pid throughout. The re-signed `ssh` in the reattached tab was refused by the closed port, plain and with `ConnectTimeout=5`, which is what "allowed" looks like. With the switch off: the daemon ended, the sessions ran on, the warning came when the window came back, a new tab's session was started by the app, and with the switch on again the next was the daemon's.

**Not measured.**

- **Files and Folders, the microphone and the camera.** The VM has SIP off and enforces none of them, and has no such hardware. Apple Events says that tccd takes a program in the bundle for the app; folders go through the sandbox extension and may differ.
- **Logout**, and whether sessions live through the switch and an unregistration on a Mac with SIP on as they did on the VM.
- **A universal binary**, which has two UUIDs, and two copies of the app registering one label.

**What follows for whoever tests or scripts.** The daemon and every session are processes named `Hangar`: `killall Hangar` and `pkill -x Hangar` end all of them. The app is the one whose command line is the program alone.

