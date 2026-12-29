//
//  WindowSheet.swift
//  Zutto
//

/// A sheet or an alert of Zutto's own window. The window shows one at a time
/// (`WorkspacesState.sheetToShow`), as SwiftUI loses one that is presented behind another.
/// The one that is up stays until there is nothing left for it, and then the first of these
/// there is something for comes up. So nothing that comes by itself takes a sheet away that
/// the person is in the middle of; what they ask for is refused while one is up.
///
/// The question before closing is not one of them. AppKit puts it up at once, on the sheet
/// the window shows if it shows one (`CloseQuestionAlert`), which therefore has to stay.
///
/// A new sheet or alert of the window is a case here, and the compiler asks for the rest.
nonisolated enum WindowSheet: CaseIterable, Sendable {
    /// The system's panel for a directory on this Mac.
    case directoryPanel

    /// The name of a new folder.
    case newFolder

    /// The offer of the person's Ghostty settings, and what became of it.
    case ghosttyImport

    /// The offer to configure Zutto with Claude Code, and what became of it.
    case claudeSkill

    /// The Claude Code sessions to bring over.
    case claudeImport

    /// The question before a change of the machines, asked in this window.
    case machinesQuestion

    /// Why the config was not opened.
    case configFailure

    /// Why `remotes.json` was not changed.
    case machinesFailure

    /// The machines whose agents are older than this Zutto.
    case agentUpdate

    /// A program's read or write of the clipboard.
    case clipboard
}
