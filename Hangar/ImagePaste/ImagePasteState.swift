//
//  ImagePasteState.swift
//  Hangar
//

/// The images pasted into tabs on other machines: which tabs send some now, and what
/// the window says over a tab's terminal about them.
nonisolated struct ImagePasteState: Equatable {
    /// The note over each tab's terminal. A tab that sends images has its `sending`
    /// note until they are kept, and takes no other paste of images meanwhile.
    var notes: [WorkspaceTab.ID: ImagePasteNote] = [:]

    /// The number of each note that goes away by itself, so that the end of one is not
    /// the end of a newer one in the same tab.
    var numbers: [WorkspaceTab.ID: Int] = [:]

    /// How many such notes were shown: the number of the last one.
    var shown = 0
}
