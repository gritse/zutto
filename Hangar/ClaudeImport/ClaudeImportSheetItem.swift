//
//  ClaudeImportSheetItem.swift
//  Hangar
//

/// What the sheet "Import Claude Code Sessions" is presented from: the import it shows.
///
/// A sheet is told apart from the next one by the id of what it is presented from.
/// There is one import at a time, so every item has the same id: the sheet stays open
/// while the list comes in and the ticks change, and keeps what it shows while it closes.
/// The id is the sheet's, and says nothing about the import.
nonisolated struct ClaudeImportSheetItem: Identifiable, Equatable, Sendable {
    let claudeImport: ClaudeImport

    var id: Int { 0 }
}
