//
//  ReadmeSamples.swift
//  ZuttoEngineDemo
//

// The code of `ZuttoEngine/README.md`, compiled: each piece between a line that
// names it and the next such line is in the README word for word, which
// `ZuttoMobile/check.sh --text` holds. So a sample that no longer compiles breaks
// this app's build, and the README cannot go stale. Nothing here is used by the
// app.

// sample: first-preview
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

// sample: own-data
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

// sample: change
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

// sample: drag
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

// sample: terminal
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

// sample: end
