//
//  ImagePasteReducer.swift
//  Hangar
//

/// Images pasted into a tab on another machine are sent there and kept, and their
/// paths there pasted in their place, as herdr does: each escaped as a file copied in
/// Finder is (`String.shellEscaped`), which leaves the paths the machine prints, with
/// no space or special in them, bare. While a tab sends, nothing is pasted into it,
/// and another paste of images there is not taken. A machine that is not reached, or
/// an image that is not kept, says so over the tab's terminal for a while, and
/// nothing is pasted.
///
/// - Parameter target: Where the action's tab sends images, as the window knows it now.
nonisolated func imagePasteReduce(state: inout ImagePasteState, action: ImagePasteAction, target: ImagePasteTarget) -> [ImagePasteEffect] {
    switch action {
    case .pasted(let tab, let images):
        guard !images.isEmpty, state.notes[tab]?.isSending != true else {
            return []
        }

        switch target {
        case .none:
            return []

        case .notReached(let name):
            return state.show(.notReached(machine: name), in: tab)

        case .machine(let machine):
            state.notes[tab] = .sending(machine: machine.name)
            state.numbers[tab] = nil

            return [.stage(tab, images, on: machine)]
        }

    case .staged(let tab, let paths):
        guard state.notes[tab]?.isSending == true else {
            return []
        }

        state.notes[tab] = nil

        return [.paste(tab, paths.map(\.shellEscaped).joined(separator: " "))]

    case .failed(let tab, let error):
        guard case .sending(let machine) = state.notes[tab] else {
            return []
        }

        return state.show(.failed(error, machine: machine), in: tab)

    case .noteEnded(let tab, let number):
        guard state.numbers[tab] == number else {
            return []
        }

        state.notes[tab] = nil
        state.numbers[tab] = nil

        return []
    }
}

private nonisolated extension ImagePasteState {
    /// Shows a note over the tab's terminal, which goes away by itself.
    mutating func show(_ note: ImagePasteNote, in tab: WorkspaceTab.ID) -> [ImagePasteEffect] {
        shown += 1
        notes[tab] = note
        numbers[tab] = shown

        return [.endNote(tab, number: shown)]
    }
}
