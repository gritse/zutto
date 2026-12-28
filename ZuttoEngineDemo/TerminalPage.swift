//
//  TerminalPage.swift
//  ZuttoEngineDemo
//

import SwiftUI
import ZuttoEngine
import ZuttoTerminal

/// A tab's terminal, with what the engine says of it as text, a row of plain buttons
/// and a field for a message. In sight it attaches its tab; what covers the terminal
/// is said in words above it, with the button that goes with it.
///
/// The buttons at the top are there to try what lets a tab go: the same tab in a
/// second surface, another tab in this surface, a sheet and a full-screen cover over
/// it.
struct TerminalPage: View {
    @Environment(ZuttoStore.self) private var store
    @Environment(\.dismiss) private var dismiss

    /// The tab the page was opened for.
    let id: WorkspaceTab.ID

    /// Whether the page was pushed over another page of the same tab, which its
    /// title says: whoever looks, or a test, sees which of the two is on top.
    var isSecond = false

    /// The tab the surface shows, which the page can change.
    @State private var shown: WorkspaceTab.ID?

    @State private var isSheetUp = false
    @State private var isCoverUp = false

    var body: some View {
        let terminal = store.terminal(for: shown ?? id)

        VStack(spacing: 0) {
            TerminalFacts(
                cover: terminal.cover,
                hasPicture: terminal.hasPicture,
                takesInput: terminal.takesInput,
                refusedInputs: terminal.refusedInputs,
                doubtfulInput: terminal.doubtfulInput,
                messageInDoubt: terminal.messageInDoubt?.text,
                grid: terminal.grid,
                isFocused: terminal.isFocused
            )

            CoverNotice(cover: terminal.cover) { action in
                switch action {
                case .tryAgain: terminal.tryAgain()
                case .showHere: terminal.showHere()
                case .startAgain: terminal.startAgain()
                case .dealWithDoubt:
                    terminal.doubtfulInput = nil
                    terminal.messageInDoubt = nil
                }
            }

            TerminalSurface(terminal)
                .opacity(terminal.cover == nil ? 1 : 0.4)
                .accessibilityIdentifier("terminal")

            KeyButtons(terminal: terminal)
            MessageField(terminal: terminal)
        }
        .navigationTitle((store.tab(terminal.id)?.label ?? "Terminal") + (isSecond ? " again" : ""))
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItemGroup(placement: .topBarTrailing) {
                NavigationLink("Again", value: Route.terminalAgain(terminal.id))

                Button("Other") {
                    shown = otherTab(than: terminal.id)
                }

                Button("Sheet") {
                    isSheetUp = true
                }

                Button("Cover") {
                    isCoverUp = true
                }
            }
        }
        .sheet(isPresented: $isSheetUp) {
            OverTerminalPage(title: "A sheet")
        }
        .fullScreenCover(isPresented: $isCoverUp) {
            OverTerminalPage(title: "A full-screen cover")
        }
        .onChange(of: terminal.cover, initial: true) { _, cover in
            if cover == .gone {
                dismiss()
            }
        }
    }

    /// The next tab of the same workspace, or the same one when it is alone.
    private func otherTab(than id: WorkspaceTab.ID) -> WorkspaceTab.ID {
        guard let tab = store.tab(id), let tabs = store.workspace(tab.workspace)?.tabs, let index = tabs.firstIndex(of: tab) else {
            return id
        }

        return tabs[(index + 1) % tabs.count].id
    }
}
