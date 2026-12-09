//
//  ImagePasteEffect.swift
//  Hangar
//

nonisolated enum ImagePasteEffect: Equatable, Sendable {
    /// Keep the images on the machine, one after the other, and answer with `staged`,
    /// or with `failed` at the first that is not kept.
    case stage(WorkspaceTab.ID, [PastedImage], on: RemoteMachine)

    /// Paste the text into the tab's terminal, as a paste: bracketed when the program
    /// asked for that.
    case paste(WorkspaceTab.ID, String)

    /// Answer with `noteEnded` once the note has been shown a while.
    case endNote(WorkspaceTab.ID, number: Int)
}
