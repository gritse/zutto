//
//  FakeProgramFiles.swift
//  Hangar
//

/// Files as a test has them: the programs of a test are no files, and two paths lead
/// to the same one when they are the same text.
final class FakeProgramFiles: ProgramFileComparing {
    func isSameFile(_ one: String, _ other: String) -> Bool {
        one == other
    }
}
