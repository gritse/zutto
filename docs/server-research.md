# Server research: herdr, herdr-app, herdr-core, SwiftTerm

How Hangar could move its shells into a server process: one that keeps running when the app quits, runs on another machine over SSH, and brings Claude Code sessions back after a restart. What the herdr projects do, and which parts SwiftTerm already has.

## Status

- **Written on 2026-11-27 against Hangar at `d0d0ced`.** "Hangar today" means that commit.
- **Extended on 2026-11-28** with §9–§12: cheaper paths than the full server, what a tmux test showed, dtach, and the server's language. The goal agreed then: **remote Claude sessions that survive closing Hangar.**
- **Changed on 2026-12-02:** the server is built in steps, starting inside the app ("The plan in steps"). "The plan in short" and the decisions below describe where the steps could end, not what is built first.
- **Extended on 2026-12-02** with §12.2, after step 1 was built (#77): which questions the headless terminal answers. That table was run, in Hangar's unit tests and in the app.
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
| 3 | 0.4 | `hangar-session` is detached like a tmux session and listens on a Unix socket. Quitting leaves it running, and the app attaches again at launch | #57, #75, #61 |
| 4 | 0.5 | The same over ssh: `ssh host hangar-session connect <socket>`. Process and Claude tracking run next to the shells | #16, #60, #62 |
| 5 | later | One daemon per machine instead of a process per session, only if needed | #79 |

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

- **Paint** (`viewers.rs:496`, `ghostty-vt` `paint()`):
  1. `CAN` (0x18), because the viewer's parser may be mid-sequence
  2. up to `history` scrollback lines
  3. the screen with modes, cursor and title
  4. win32-input-mode state
  5. status records
  6. any escape sequence the core has only half received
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

The paint, as herdr-core builds it:
1. `CAN`
2. `ansiRepresentation()` of scrollback and screen
3. the cursor position
4. sequences that restore the modes from `TerminalInputStateSnapshot`
5. title and status

**Check first:** whether SwiftTerm resets its parser on `CAN` (it does not, in a `CSI`: §12.2), and what `ansiRepresentation()` leaves out that the paint must add (inline images, margins, the alternate buffer's contents).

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
