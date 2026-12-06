//
//  SystemProgramFiles.swift
//  Hangar
//

import Darwin

/// Whether two paths lead to one file, as the system tells files apart: by the device
/// a file is on and its number there. Paths are not compared as text, which differs
/// in the case of a letter or by a link on the way for one and the same file. A path
/// that leads to nothing, as the old one of an app that was moved, leads to no file
/// that is the same as any.
final class SystemProgramFiles: ProgramFileComparing {
    func isSameFile(_ one: String, _ other: String) -> Bool {
        var first = stat()
        var second = stat()

        guard stat(one, &first) == 0, stat(other, &second) == 0 else {
            return false
        }

        return first.st_dev == second.st_dev && first.st_ino == second.st_ino
    }
}
