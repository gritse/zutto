//
//  ImagePasteReducer.swift
//  Zutto
//

/// Images pasted into a tab on another machine are sent there and kept, and their
/// paths there pasted in their place, as herdr does: each escaped as a file copied in
/// Finder is (`String.shellEscaped`), which leaves the paths the machine prints, with
/// no space or special in them, bare.
///
/// - ⌃V is taken only in a tab whose program says it is Claude Code, which reads an
///   image on ⌃V from the clipboard of its own machine; in any other it goes to the
///   program as it was.
/// - Images dropped onto the terminal are sent as ⌘V sends them.
/// - While a tab sends, Zutto pastes nothing of its own into it, and another paste of
///   images there is not taken, with a beep.
/// - A machine that is not reached, a paste of too many images, images that were not
///   kept and paths that could not be pasted say so over the tab's terminal, for a
///   few seconds once the tab is shown; nothing is pasted.
nonisolated func imagePasteReduce(state: inout ImagePasteState, action: ImagePasteAction, context: ImagePasteContext) -> [ImagePasteEffect] {
    switch action {
    case .pasted(let tab, let trigger, let origin):
        if origin == .controlV, !context.runsClaudeCode {
            return [.passControlV(tab)]
        }

        guard state.notes[tab]?.isSending != true else {
            return [.beep]
        }

        switch context.target {
        case .none:
            return origin == .controlV ? [.passControlV(tab)] : []

        case .notReached(let name):
            return state.show(.notReached(machine: name), in: tab, isShown: context.isShown)

        case .machine(let machine):
            guard trigger.count <= PastedImage.countLimit else {
                return state.show(.failed(.tooMany, machine: machine.name, count: trigger.count), in: tab, isShown: context.isShown)
            }

            state.notes[tab] = .sending(machine: machine.name, count: trigger.count)
            state.numbers[tab] = nil

            return [.stage(tab, trigger, on: machine)]
        }

    case .staged(let tab, let paths):
        guard case .sending(let machine, _) = state.notes[tab] else {
            return []
        }

        state.notes[tab] = nil

        return [.paste(tab, paths.map(\.shellEscaped).joined(separator: " "), machine: machine)]

    case .failed(let tab, let error):
        guard case .sending(let machine, let count) = state.notes[tab] else {
            return []
        }

        return state.show(.failed(error, machine: machine, count: count), in: tab, isShown: context.isShown)

    case .notPasted(let tab, let machine):
        return state.show(.notPasted(machine: machine), in: tab, isShown: context.isShown)

    case .noteEnded(let tab, let number):
        guard state.numbers[tab] == number else {
            return []
        }

        state.notes[tab] = nil
        state.numbers[tab] = nil

        return []
    }
}

nonisolated extension ImagePasteState {
    /// Has the note of the tab the window shows start going away, when it waited for
    /// the tab to be shown.
    mutating func noteShown(in tab: WorkspaceTab.ID?) -> [ImagePasteEffect] {
        guard let tab, let note = notes[tab], !note.isSending, numbers[tab] == nil else {
            return []
        }

        return startEnding(tab)
    }

    /// Forgets the notes of tabs that are gone.
    mutating func forgetTabs(notIn tabs: Set<WorkspaceTab.ID>) {
        for tab in notes.keys where !tabs.contains(tab) {
            notes[tab] = nil
            numbers[tab] = nil
        }
    }

    /// Shows a note over the tab's terminal, which goes away a while after the tab is
    /// shown.
    fileprivate mutating func show(_ note: ImagePasteNote, in tab: WorkspaceTab.ID, isShown: Bool) -> [ImagePasteEffect] {
        notes[tab] = note
        numbers[tab] = nil

        return isShown ? startEnding(tab) : []
    }

    private mutating func startEnding(_ tab: WorkspaceTab.ID) -> [ImagePasteEffect] {
        shown += 1
        numbers[tab] = shown

        return [.endNote(tab, number: shown)]
    }
}
