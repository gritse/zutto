# Architecture

Swift / SwiftUI macOS app with `MainActor` default isolation. Plain Apple stack plus SwiftTerm, no third-party architecture libraries.

The rules below are adapted from two sibling projects: the reducer setup of `AppKitTable` (`../AppKitTable/AppKitTable/Store`) and the guidelines of `Todo` (`../Todo/docs/CODE_GUIDELINES.md`).

## 1. Unidirectional data flow, Redux-style

State flows down, actions flow up. Views never change shared state directly.

```
            state (read)   ┌─────────┐   send(action)
          ┌────────────────│  Store  │◄──────────────┐
          │                └────┬────┘               │
          ▼                     │ runs               │
       ┌──────┐           ┌─────▼─────┐          ┌──────┐
       │ View │           │  Reducer  │          │ View │
       └──────┘           └─────┬─────┘          └──────┘
                                │ returns
                          ┌─────▼─────┐   results come back
                          │  Effects  │── as actions ──► Store
                          └─────┬─────┘
                                ▼
                    shells, files, AppKit views
```

Each feature has these pieces, one per file:

- **State** (`WorkspacesState`): a `nonisolated struct`, `Equatable`, made of value types only. It holds everything the feature's views render. No classes, no `NSView`, no closures.
- **Action** (`WorkspacesAction`): a `nonisolated enum` listing everything that can change the state. That covers what the person does (`addWorkspace`) and what happens outside (a shell exited, a terminal changed its title).
- **Reducer** (`workspacesReduce(state:action:)`): a `nonisolated` free function taking `inout` state and an action. It is the only place the state changes. It does no side effects: no I/O, no AppKit, no clock, no randomness. New ids come from a counter kept in the state, so the same state and action always give the same result.
- **Effect** (`WorkspacesEffect`): an enum describing the side effects the reducer wants (start a shell, close the window). The reducer returns `[Effect]`; it never runs them.
- **Store** (`WorkspacesStore`): an `@Observable final class` with no SwiftUI import. It exposes the state, read-only, and `send(_:)`. `send` takes one action at a time: it runs the reducer, then executes the returned effects. An action that one of those effects sends does not start in the middle of them: it waits, and is taken when they are done. All of them are taken before the outermost `send` returns, so the new state is readable right away, with everything the effects answered at once.

A feature that has no side effects yet has no Effect type, and its reducer returns nothing. Add the Effect enum, and the return value, with the first side effect.

A part of a feature with a reducer of its own (`tabsReduce`, called from `workspacesReduce`) works on its slice of the state and returns its own effects. The parent carries them nested and unchanged (`.tabs(TabsEffect)`), so every effect a store receives is one it carries out. What the part cannot do alone belongs to the parent: the part's reducer returns it beside the effects, as a named tuple, and the parent acts on it in the same pass. `tabsReduce` returns the tabs the person asked to close, `claudeImportReduce` the sessions to bring over, `remotesReduce` the machines that went and came. The parent does not look at the part's action to find that out.

No action is a command from the reducer to itself. What one case of a reducer shares with another is a helper function that changes the state, not an action the reducer sends itself.

Around these pieces:

- **View** renders what the store shows and calls `store.send(…)`. Local, view-only `@State` is fine for text fields, focus, hover and sheet visibility: nothing another view or the store needs.
- **What a view reads**: not `store.state`. The store is observed property by property, and `state` is one property: a view that reads any of it in `body` draws again on every change to all of it, such as each title a terminal in another workspace reports. The store gives each part the views show as a property of its own (`store.workspaces`, `store.selectedWorkspace`, `store.config`, `store.enabledCommands`), made with `observed(_:as:)` in an extension of the store, and a view reads those. `store.state` is for what is not a view body: tests, the app delegate, the closure of a button.
- **Binding to state**: give the store a computed property whose getter reads its part of the state with `observed(_:as:)` and whose setter sends an action, then bind with `$store.property`. Do not build a `Binding(get:set:)` from closures.
- **Effect handler**: an object that owns what cannot live in the state, such as terminal views and their processes. The store calls it to execute effects, and it reports results back by sending actions. A part of a feature that has effects of its own has a handler of its own, which takes them whole (`closing.execute(effect)`) and reports through one closure that takes the part's action. The store routes, and decides nothing.
- **Service**: talks to the outside world (files, processes). A protocol with one live implementation and one in-memory fake. It throws on failure and holds no UI state. Effect handlers call services; views and reducers never do.
- **Model** (`Workspace`): plain `nonisolated` value types (`struct`/`enum`, `Sendable`) that cross layer boundaries.
- **The terminal's session side** (the package `HangarRelay`, its library of the same name): what holds the shell of a tab behind the relay and reads its output before the window does. It sits below the `TerminalSessions` service. Reducers, stores and views never see it, and it knows nothing of them (see "The session side" in `project-structure.md`). The window's side calls it through the `ShellRelaying` protocol, on the main actor, and what it calls is a client (`SessionClient`): the client speaks the session protocol to a server (`SessionServer`), which calls the session side from an actor of its own. On this Mac the server and the session side run in the app's own executable, started as `Hangar session serve`: one process for each tab on the relay, the child of Hangar's daemon and started to answer for itself to the system's privacy (disclaimed), so that it is Hangar to macOS for as long as it runs. The daemon is the app's executable too (`Hangar daemon`), a launch agent the system keeps. The app asks the daemon to start a session (`SessionStarting`, with `DaemonSessionStarter` over `SessionDaemonAsking`) and starts it itself while the daemon cannot be used (`ProgramSessionStarter`). Whether the daemon can be used is one fact, who starts the sessions (`DaemonStanding`), kept by `DaemonReadiness`; what is done to get the daemon ready is decided by a table and nowhere else (`DaemonRoute`: everything that decides is in its `Situation`, and `DaemonReadiness` only carries out the step it names), each remedy once in the life of the app. The launch agent is registered through `LaunchAgentManaging` only when a session is asked for: looking, at launch, when the window comes to the front, and when a saved layout brought the window's only sessions on this Mac, never registers, unregisters or kickstarts; it may ask a daemon of another build to restart. No test does any of it. What the system says of the agent now wins over a refusal the app kept, whenever it says that it has the agent, and the refusal then ends, so that it does not come back when the agent is unregistered later. A look ignores a kept refusal once the person has been back to the window: the next session asks the system again. A session whose daemon turns out to be gone, or cannot start its program, is looked into once more before the app starts it itself, and a daemon that is gone is waited for until launchd's hold is over, whatever was tried before. The exception is a daemon that took the connection and did not answer, which may have started the session all the same: the app then starts that session itself at once. Who starts the sessions is told to the window through `DaemonWatching`, as a part of its state with a reducer of its own (`daemonReduce`). A session is not the app's child and outlives the app: the app connects to its Unix socket (`SessionLaunching`), and at the next launch connects again to the session a tab was saved with, whoever started it. The protocol travels over that socket. The daemon keeps no list of sessions and never ends one: the app ends a session by its process. Nothing a mode runs imports AppKit or SwiftUI, and neither the daemon nor a session ever makes an application object: what the executable was started to be is decided from its first argument before anything of the app exists (`HangarMain`, `ProgramMode`, `BackgroundProgram`), and two tests ask the system that it has no running application for the daemon's process or a session's (`NSRunningApplication`). A daemon outlives the app that registered it, so what the two say to each other keeps its meaning between versions, both ways round: a line of JSON each way, `hello` with `build` and `executable`, `restart`, `start` with `socket` answered with `status` and `pid`, and `session serve <socket> --ready-fd N` with the line a session says on that descriptor. The app's program is a stub that only calls `HangarMain.main()`, with one Mach-O UUID for every build of a bundle identifier, set by a build phase: macOS grants the local network by that UUID and keeps only the current program's, so a session from before an update would lose it otherwise. All of the code, and every line it logs, is in the framework `HangarKit`, whose UUID is its own in every build, which the system's log, a debugger and a crash report go by (`docs/server-research.md`, section 12.10). `hangar-session` is the tool for Linux machines and for tests, and is not inside the app. A session can also be on another machine the person listed: the app then runs the system's `ssh` (`SSHRunning`, with a fake), `hangar-session` is started there by name, and `hangar-session connect` there carries the protocol on `ssh`'s standard input and output (`RemoteSessionLaunching`). Everything for a machine's tabs rides one connection, which is a service of its own (`RemoteConnecting`, with a fake): it is made once and waited for, believed for no longer than a try, and ended when the machine is given up, never because a try failed by itself; only a try that had to be cut short ends what it may have left. Whatever rode the connection and got no answer (a command that was cut short, `ssh` failing by itself, a `hello` that did not come in time) says so to the service (`doubt`) and ends nothing: the next try then does not ask `ssh` on this Mac whether the connection is there, and runs a command through it, so that one whose network is gone is cut short and ended. There is one gate for a machine's socket, which stays in the service's table also after the machine was given up. Where a session runs is said every time it is started, found or ended (`SessionPlace`): no parameter of the app's has "this Mac" as its default, neither a place nor a client's `isOnThisMac`, so that nothing is started or asked about here by an oversight for a tab that belongs elsewhere. Starting a session, and finding one again, returns at once and never throws, unlike a service otherwise: what fails is a loss, told where `outputs` end. A tab on the relay has no session inside the app. When its session cannot be started or its connection is lost, the tab says so in its terminal and its state says so too (`SessionLoss`, `TabRelayPhase`). Whether a session that is gone at launch is replaced by a new one is decided by the reducer, from the event that reports the loss, and so is which sessions closing a tab or quitting ends by their process. On another machine only a machine that answered says that a session is gone: no session listens there, or the session ended. What `ssh`'s own end means for a tab is in one table (`RemoteStatus`), and a machine that was not reached, a program that is missing or too old there, a connection that was lost and one that ended before the session spoke never have a new session started in a tab's place. No call waits. The session side's work runs on SwiftTerm's threads and in actors of its own, and what it has for the window is decoded off the main actor and arrives as one ordered stream that is read on it. What the shell is to the system, its process and what has its terminal's foreground, is not asked of the session side: it tells it in that stream, and the client keeps what it told last, which between two outputs can be a few seconds old. The app never asks its own system about the processes of a shell on another machine, whose ids name other processes here: `ProcessInspector` is handed `TabShell.localProcesses` alone, which is `nil` for such a shell. What a tab on another machine cannot do yet is named on its workspace's host (`WorkspaceHost.knowsTabDirectories`, `tracksClaudeSessions`), and asked for by that name. What the terminal learns from the output, a title, what a program reports about itself and whether a full-screen program has the terminal, is told by the session side in that stream (`RelayOutput`), never by the window's view, which reads the same bytes: a tab can be without a view. What depends on where in the stream it happens, happens there and not when it is asked for: a tab's terminal view is taken away, and a fresh one painted, at a place the session side marks (`RelayOutput.detached`, `.painted`), and the tab's state follows the event its session then reports. A window that connects to a session gets what the session tells from the place the session side marks for it (`.windowConnected`), and nothing from before it but the shell's end. The adapters for SwiftTerm's delegate protocols there (`ShellPipe`, `RelayScreenHost`) are classes, because a delegate has to be one.

Dependencies point downward only. A view never spawns a process or reads a file.

## 2. State

- Represent an async lifecycle with one enum, not scattered flags:
  ```swift
  enum Phase { case idle, loading, loaded, failed(message: String) }
  ```
- Derived values (`selectedWorkspace`, `isEmpty`) are computed properties on the State struct, so views stay free of logic. The store's property for one reads it from there (`observed(\.selectedWorkspace, as: \.selectedWorkspace)`).
- Prefer identity-based collections (`[Workspace]` keyed by `id`) and update by `id`.
- A store is created once, by whoever its feature lives as long as, and passed down by `init` or `@Environment`. That is the root view of the feature, or the app delegate when the app itself needs the store: the window's store is created there, because quitting has to ask it what is still running. A child view receives either the store or plain models, never both.

## 3. No logic in views

A view body contains layout, modifiers, bindings and `store.send` calls. It does not contain:

- data transformation, sorting, filtering, or formatting beyond built-in styles (`Text(date, style: .date)`)
- conditionals that encode a rule (put the rule in the reducer or the State, expose a `Bool`)
- `Task { }` bodies with more than one store call
- `do`/`catch`, `try`, file access, process handling

A computed property in a view that needs more than one line belongs on the State.

## 4. Small, self-contained views

- One view per file (see `project-structure.md`).
- One responsibility per view. A `body` of around 40 lines is the smell threshold.
- A subview is self-sustained: inputs arrive through `init` parameters, `@Binding` or `@Environment`. It does not reach into a parent's store or globals.
- Leaf components (row, empty state, error banner) take plain models and closures, not stores, so they are reusable and easy to preview.
- A leaf that reports one or two things takes a closure for each (`RenamePopover(commit:)`). A leaf that reports more takes one `send` closure for an action type of its own, scoped to what it shows: `WorkspaceRow` takes `(WorkspaceAction) -> Void`, `TabStripItem` takes `(TabAction) -> Void`. It never takes the window's action, with which it could send what is not about its row. The view that holds the store wraps it: `store.send(.workspace(workspace.id, $0))`.
- A leaf says what happened (`.renameEnded`), and the reducer decides what follows from it (the keyboard goes back to the terminal).
- Every view has a `#Preview` that needs no system access: it starts no shell and reads no file. A view that hosts a real terminal gets its preview through a fake.

## 5. Files

- Folder layout and one-type-per-file are in `project-structure.md`.
- About 150 lines per file is the soft limit.
- Reducers are exempt from that limit. A reducer is the single place where a feature's state transitions live, so it grows with the feature, and splitting it to stay under a line count would scatter the logic. Split a reducer only along a real boundary, by giving a part of the state its own reducer that the parent calls, as `tabsReduce` is called from `workspacesReduce`.

## 6. Concurrency

- `async`/`await` only. Completion-handler and delegate APIs are wrapped inside the service or effect handler, never above it.
- The project uses `MainActor` default isolation. Stores, effect handlers, services and views run on the main actor. State, actions, models and reducers are `nonisolated`, so tests and any other context can use them.
- Events from a long-lived source (terminal delegate callbacks, file watching) become actions sent to the store.
- An effect returns without waiting for an action: the store takes the next action only when the effects of the one before have returned. What blocks until the person answers, such as `NSApp.terminate` or a modal alert, starts from the run loop (`RunLoop.main.perform`), not from the effect and not from a task.
- Nobody sends an action and then reads the state for an answer that an effect has yet to give. An answer travels as an action or an effect: the app learns whether it may quit from the `answerQuit` effect, not from the state after `send`.
- No `DispatchQueue`, and no `Task.detached` without a written reason. One place hands a queue to the system: `BonjourLocalNetworkPrompt` gives `NWBrowser` the main queue, because the Network framework reports on a dispatch queue and has no other way. Nothing of ours is put on it.
- A thread that is not ours and has to be held back, as the one SwiftTerm reads a shell on, waits on a lock with a condition (`RelayInbox`). Nothing of ours blocks a thread otherwise.
- A file descriptor is read with `read(2)` and written with `write(2)`, set not to block; `DescriptorWatch` says when, wrapped in the transport (`DescriptorTransport`): on macOS it is `FileHandle`'s `readabilityHandler` and `writeabilityHandler`, on Linux a dispatch source on the descriptor itself, on the system's queue, because Foundation there watches a duplicate that a program started meanwhile would inherit (macOS's does too: #102). It is for pipes and sockets: a device is not watched on Linux. What arrives is a stream, and `send` never waits. A signal is taken through a dispatch source wrapped as a stream (`SignalStream`), because a signal handler may do next to nothing; no queue of ours is made for it, the signal is ignored before the stream is asked for, and the stream is handed out once its sources watch. A child process's end is taken from `Process.terminationHandler`.
- A Unix socket is made, bound, listened on and connected to with the system's calls. The listening socket is set not to block; connecting to a local socket does not wait, which Linux has to be asked for (`Platform.connect`: a session that accepts nothing is `noAnswer`, not a wait), and the transport sets the connection not to block. `DescriptorWatch` says when a connection waits (`SessionListener`), and a connection is accepted in the server's actor, where the shell is forked, so that no shell gets a descriptor before it is closed on exec. In the app a socket is connected to on the main actor, where the app forks its own shells, for the same reason. A session process is the daemon's child, and nobody waits for it: the daemon ignores the signal for a child's end, so nothing in the daemon runs a program for how it ended, and a session that `hangar-session start` or `Hangar session start` left is nobody's child. It is started with `posix_spawn`, never with `fork`. What a system does its own way, the peer of a connection, connecting without waiting, asking whether something listens at a path, naming a socket only if nothing has the name, starting a program that inherits nothing, starting one that answers for itself to the system's privacy, keeping a write to a connection nobody reads from ending the process, which a socket is told when it is made, when a process started, is asked of `Platform`, and nowhere else.
- What is waited for with a limit, and cannot be cancelled, is waited for with `TimeLimit`, not with a group of tasks, which would wait for the task that never ends.

## 7. Errors

- Services throw typed errors (`enum ConfigError: Error`).
- Effect handlers catch them and send a failure action; the reducer puts the failure into the state. Errors are never rethrown to views.
- Views display what the state exposes. No `try` in a view.

## 8. Misc

- No force unwraps, `try!` or `as!` outside tests.
- `Logger` (os) instead of `print`. `hangar-session` on Linux, where there is none, writes its log to the system's with `vsyslog`, in `HangarSession/` alone.
- User-facing strings go through the string catalog.
- Dead code is deleted, not commented out.
- Prefer `let` and value types. Classes only for stores, effect handlers, services and AppKit subclasses.

## 9. Tests

- Tests use Swift Testing.
- Every reducer gets unit tests: given a state, apply one action, assert the resulting state and the returned effects.
- A reducer test is about one action. Earlier actions may build the state it starts from; the assertions are about the last one. Names describe behaviour: `closingSelectedWorkspaceSelectsItsNeighbor`.
- Prefer `expect(_:on:effects:)` from `HangarTests/Support`, which checks the whole state and every effect, so a change the test did not name fails it.
- Start from the shared fixtures: `Workspace.sample`, `WorkspacesState.sample` and `tabID` (see "Samples" in `project-structure.md`). A private builder in a test file is for a starting point only that file needs.
- A test that reads or writes files does it in a `TemporaryFolder` from `HangarRelayTestSupport`.
- A store test may send several actions, because it checks what a sequence does to the services. Compare the fake's whole `calls` log where the order or "nothing else happened" matters.
- Effect handlers are tested against fake services. No real shell in tests. A test may start `hangar-session`, from beside the app the tests run in or beside the tests' bundle, where Xcode builds it, or from where `HANGAR_SESSION_TOOL` says, as the tests built for Linux are told, and speak the protocol to it. A test may also start the app's own executable in a mode, `session …` or `daemon --socket <path>`, on a socket in the tests' folder. Where a test needs a program on a pty, it is `/bin/pwd`, which ends at once, `/bin/cat`, which stays, or `/bin/ls` in `/dev/fd`, which shows what it was started with. A session outlives the test that started it, so such a test runs inside `SessionSandbox.run`, which ends every session the test started and removes its sockets, also when the test fails.
- No test registers, unregisters or kickstarts a launch agent, and none makes an object of the system's service management: the agent is a fake (`FakeLaunchAgent`), and so is the daemon where a test is about what is done with its answers (`FakeSessionDaemon`). A daemon a test needs for real is its own, started with `daemon --socket`, never the one of a build. The app that hosts the tests is handed `FakeDaemonWatcher` and `FakeLocalNetworkPrompt`, beside `FakeSessionLauncher`.
- No test runs `ssh`. What makes `ssh`'s argument lists is tested as values, the shared connection with `FakeSSH`, and the launcher of sessions on other machines with `LocalToolSSH`, which runs the session program on the test's own Mac in `ssh`'s place, so that it starts, finds and ends real sessions by name. The app that hosts the tests is handed `FakeRemoteSessionLauncher` and `FakeRemoteConnections`.
- A test that waits for something to happen waits for that thing (`waitUntil`), or until what it tests says that nothing is on its way any more (`ClaudeSessionTracker.isIdle`, `WorkspacesStore.hasNoClaudeQuestionOnItsWay`), and does not assert after a fixed sleep or against a clock: at the start of a full run the main actor and every core are busy for seconds. A limit of the code under test that such a run could reach, as how long a daemon has to answer, is made long in a test that is not about it. Such an idle read counts the tasks that are under way, also the cancelled ones that have not ended yet, and not what is kept about them. The rule is about waiting for something to happen. Two kinds of test sleep and are right to: a test of a delay itself, and a test that nothing happens, which has nothing to wait for (`DebouncerTests`, `DelayedLayoutSaveTests`, `FirstPromptWaitTests` and `RelayedShellLossTests` have both). Such a sleep is long against the delay it is about.
- A test says "on this Mac" short, with the helpers in `HangarTests/Support/OnThisMac.swift`. The app's own code says where every time.
