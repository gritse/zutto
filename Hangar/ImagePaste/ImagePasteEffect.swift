//
//  ImagePasteEffect.swift
//  Hangar
//

nonisolated enum ImagePasteEffect: Equatable, Sendable {
    /// Read the images (the pasteboard's picture, now) and keep them on the machine,
    /// then answer with `staged`, or with `failed`.
    case stage(WorkspaceTab.ID, ImagePasteTrigger, on: RemoteMachine)

    /// Paste the text into the tab's terminal, as a paste: bracketed when the program
    /// asked for that. Answer with `notPasted` when the tab has no terminal.
    case paste(WorkspaceTab.ID, String, machine: String)

    /// Hand ⌃V to the tab's program, as the key would have been.
    case passControlV(WorkspaceTab.ID)

    /// Say with a beep that a paste was not taken.
    case beep

    /// Answer with `noteEnded` once the note has been shown a while.
    case endNote(WorkspaceTab.ID, number: Int)
}
