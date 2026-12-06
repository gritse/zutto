//
//  ProgramFileComparing.swift
//  Hangar
//

/// Whether two paths lead to one file: the program of this app, and the one the
/// daemon says it starts sessions from. The live one asks the system about the files
/// (`SystemProgramFiles`); a test, whose programs are no files, hands in a fake that
/// compares the paths.
protocol ProgramFileComparing: AnyObject {
    /// Whether two paths lead to the same file. A path that leads to nothing leads
    /// to no file that is the same as any.
    func isSameFile(_ one: String, _ other: String) -> Bool
}
