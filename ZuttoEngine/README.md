# ZuttoEngine

Everything Zutto's iPhone app does below its screens: it knows the machines, keeps an SSH connection to each, follows the Zutto there, asks it for changes and runs a tab's terminal. **A screen reads objects and calls functions**, and never meets SSH, a protocol, a file or the keychain. You draw the screens in `ZuttoMobile/`, which is yours; this page is all you need of the rest.

**Your first five minutes.** Open `Zutto.xcodeproj`, scheme `ZuttoMobile`, an iPhone Simulator with iOS 27. (Under the scheme `ZuttoMobile (Release)` every preview is empty.) The first build stops at the terminal library's build plug-in: choose Product > Build, click the issue "SwiftTermBuildInfoPlugin … must be enabled", and **Trust & Enable**, once on a Mac. The canvas starts paused: click its arrow. **The first preview takes a few minutes**, as it builds the SSH and terminal libraries and starts a Simulator (3 min 45 s on a small four-core Mac); every later one about a quarter of a minute.

## Import, and the first preview

<!-- sample: first-preview -->
```swift
import SwiftUI
import ZuttoEngine

struct HomeScreen: View {
    @Environment(ZuttoStore.self) private var store

    var body: some View {
        List(store.machines) { machine in
            Section(machine.name) {
                ForEach(machine.workspaces ?? []) { workspace in
                    ForEach(workspace.tabs) { TabLine(tab: $0) }
                }
            }
        }
    }
}

/// Reads the tab's object: a changed dot draws this row again, and no other.
struct TabLine: View {
    let tab: WorkspaceTab

    var body: some View {
        Label(tab.label, systemImage: tab.signal == .needsYou ? "exclamationmark.circle" : "terminal")
    }
}

#Preview {
    HomeScreen().environment(ZuttoStore.preview())
}

#Preview("A machine that refuses the login") {
    HomeScreen().environment(ZuttoStore.preview(.loginRefused))
}
```

`machine.workspaces` is every workspace in one flat list; the folders the person made are in `machine.items`.

`ZuttoStore.preview()` is **the real engine over played machines**: nothing is read, kept or connected, and everything works in it (a new tab, a name, a move, closing, a machine added and its host key trusted). Only a Debug build has its data. The scenes are `PreviewScene`'s cases, each named for what it shows: `.everyday` (the default), `.firstLaunch`, `.connecting`, `.hostKeyUnknown`, `.hostKeyChanged`, `.loginRefused`, `.notReached`, `.olderZutto`, `.troubles`, `.crowded`, `.longNames`, `.needsYou`, `.failedChange`, `.unreadableList`, `.keyUnusable`, `.quiet`, `.noWorkspaces`. Or put one together, and have its `director` make things happen as another Zutto, a program or the network would:

<!-- sample: own-data -->
```swift
#Preview("Machines of your own, and something happens") {
    let store = ZuttoStore.preview([
        PreviewMachine("Workshop", items: [
            .workspace("Storefront", icon: "cart", color: .blue, tabs: [
                PreviewTab("claude", signal: .working, runsClaudeCode: true),
                PreviewTab("zsh"),
            ]),
        ]),
        PreviewMachine("Attic", standing: .troubled(Trouble(.noAnswer)), items: nil),
    ])

    HomeScreen()
        .environment(store)
        .safeAreaInset(edge: .bottom) {
            Button("A tab needs me") {
                if let tab = store.machines.first?.workspaces?.first?.tabs.last {
                    store.director?.set(.needsYou, of: tab.id)
                }
            }
        }
}
```

## Five things a screen must know

1. **What is observed.** `Machine`, `WorkspaceFolder`, `Workspace`, `WorkspaceTab` and `TabTerminal` are `@Observable` objects, one for one id for the whole run. A view that reads `tab.signal` in `body` is drawn again for that dot and for nothing else, so hand a row its object, as `TabLine` above. The lists (`machines`, `items`, `tabs`) change only when something comes, goes or moves. A path holds ids, never objects (`Machine.ID`, `Workspace.ID`, `WorkspaceTab.ID` are `Hashable` and `Codable`); `store.tab(id)` is `nil` for what is gone, or not known yet after a launch.
2. **What to call at the tap, and not in `body`.** Everything that changes something: `newTab`, `newWorkspace`, `rename`, `move`, `close`, `startAgain`, `add`, `change`, `remove`, `trust`, `tryAgain`, and a terminal's `send`, `press`, `type`, `showHere`. None waits or throws: the change is in the list when the function returns, and if the machine refuses it, the list goes back and `failedChanges` says so: show that in one place, at the root, not at every button. `store.closingQuestion(for:)` belongs to the tap too, as `CloseButton` in the test app has it. Fine in `body`: `store.problems(in:)`, and `store.terminal(for:)` in the tab's own screen, never in a row.
3. **What `takesChanges` says.** Whether a machine, a workspace or a tab can be changed now: false while its machine is not connected, and for a second or two after every return to the app. Disable by it; a function called all the same fails as `.notConnected`.

<!-- sample: change -->
```swift
struct NewTabButton: View {
    @Environment(ZuttoStore.self) private var store
    let workspace: Workspace
    let open: (WorkspaceTab.ID) -> Void

    var body: some View {
        Button("New Tab", systemImage: "plus") {
            if let tab = store.newTab(in: workspace.id) {
                open(tab)
            }
        }
        .disabled(!workspace.takesChanges)
    }
}

/// Once, on the app's first screen: it says what failed, whichever button asked for it.
struct FailureAlert: ViewModifier {
    @Environment(ZuttoStore.self) private var store

    func body(content: Content) -> some View {
        @Bindable var store = store

        content.alert("Not Done", item: $store.failedChanges) { _ in } message: { Text($0.explanation) }
    }
}
```

4. **How a drag holds the lists.** A system `List` loses the drag when one of its rows moves under it, as when another Zutto moves a tab meanwhile. So tell the engine at every update of a drag; it holds what comes, goes and moves until you let go, and lets go by itself when the person changes something or leaves the app. The `reorderContainer` that goes with it is in `MachinePage.swift`.

<!-- sample: drag -->
```swift
extension View {
    func holdingLists(while dragging: ZuttoStore) -> some View {
        onDragSessionUpdated { session in
            switch session.phase {
            case .initial, .active, .ending: dragging.holdLists(true)
            case .ended, .dataTransferCompleted: dragging.holdLists(false)
            @unknown default: break
            }
        }
    }
}
```

5. **What is in doubt.** What covers a terminal is one value, `cover`; under any cover, and for up to 3 s while a connection proves itself, `takesInput` is false and what is typed is refused, counted in `refusedInputs` and never sent later. Disable a button by it, never a text field, which would lose the keyboard in the middle of a sentence: `send` answers `false`, and the field keeps its text. What was typed just before a connection went may not have arrived: `doubtfulInput` then has the message, up to seven seconds after the screen was closed, for you to put back.

<!-- sample: terminal -->
```swift
import ZuttoTerminal

/// The screen on a path, which holds the id.
struct TabScreen: View {
    @Environment(ZuttoStore.self) private var store
    let id: WorkspaceTab.ID

    var body: some View {
        TerminalScreen(terminal: store.terminal(for: id))
    }
}

struct TerminalScreen: View {
    let terminal: TabTerminal
    @State private var message = ""

    var body: some View {
        TerminalSurface(terminal)
            .opacity(terminal.cover == nil ? 1 : 0.4)
            .safeAreaInset(edge: .bottom) {
                HStack {
                    TextField("Message", text: $message).onSubmit(send)
                    Button("Send", action: send).disabled(!terminal.takesInput)
                }
            }
            .onChange(of: terminal.doubtfulInput, initial: true) { _, doubt in
                // Never over what the person has written since.
                if case .message(let text) = doubt, message.isEmpty {
                    message = text
                    terminal.doubtfulInput = nil
                }
            }
    }

    /// What is refused stays in the field.
    private func send() {
        if terminal.send(message) { message = "" }
    }
}

#Preview("Shown in another Zutto") {
    TerminalScreen(terminal: .preview(cover: .shownElsewhere))
}

#Preview("A tab of a store, by its id") {
    let store = ZuttoStore.preview()

    TabScreen(id: store.tabsWithNews[0].id).environment(store)
}
```

`import ZuttoTerminal` only where the terminal is shown, and in the entry file. In sight a `TerminalSurface` attaches its tab; popped, it lets go. `TabTerminal.preview(_:cover:hasPicture:…)` is a made-up terminal that echoes what is typed; a screen that takes the terminal, not the id, can be previewed under every cover.

## Where the model code is

`ZuttoEngineDemo/` is our very plain test app over the same interface, with every case of every closed enum listed. Take from it how a thing is written, not how it looks: `MachineList` (the list, pull to refresh), `ItemRows`, `FolderRows`, `WorkspaceRows`, `TabLink` (rows that read objects), `MachineForm` (a draft and its problems), `HostKeyQuestionSection`, `TroubleSection` (a trouble's sentence and its button), `TerminalPage` with `CoverNotice`, `KeyButtons`, `MessageField`, `MachinePage` with `ReorderPosition+Item` and `View+HoldingLists` (reordering), `CloseButton` (the closing question), `FailedChangesBar`. `ScenesPage` shows every scene and made-up terminal; its "Happen" menu is the director.

## From the preview to the app

1. **Your screen in the app.** In `ZuttoMobile/App/ZuttoMobileApp.swift` put it in place of `FirstScreen()`, whose file goes then, with `.modifier(FailureAlert())` before the `.environment(…)`.
2. **Run it on made-up data.** Product > Scheme > Edit Scheme… > Run > Arguments, and tick `-preview`. A Debug build then takes `ZuttoStore.preview()`, as it does in the canvas and under its tests.
3. **Real machines.** Without the tick the store is `ZuttoStore.live`, which begins with no machine, so the app needs a form of yours first; `MachineForm` is the model. Then put the phone's key line (`store.phoneKey`) into `~/.ssh/authorized_keys` on the machine, add it, and trust its host key.

**A Debug build reaches only the Zuttos of Debug builds** on a machine, so that trying a build never touches your sessions (`store.build.reachesDebugAgents`); the scheme `ZuttoMobile (Release)` is for your own iPhone and your everyday Zutto. It has no made-up data: a store that `preview()` makes there is empty, keeps nothing and connects to nothing (`store.isMadeUp`), so `.preview(` in the entry file stays inside its `#if DEBUG`. `ZuttoMobile/check.sh` checks that and the app's other borders, and the engine whole.
