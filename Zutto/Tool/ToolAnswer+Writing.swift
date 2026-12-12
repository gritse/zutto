//
//  ToolAnswer+Writing.swift
//  Zutto
//

import Foundation

// The one place that writes `zutto`'s answer: to standard output and standard error,
// as a command-line tool talks, where the app itself only logs.

nonisolated extension ToolAnswer {
    /// Writes the answer to the tool's standard output and standard error.
    func write() {
        if !output.isEmpty {
            FileHandle.standardOutput.write(Data(output.utf8))
        }

        if !error.isEmpty {
            FileHandle.standardError.write(Data(error.utf8))
        }
    }
}
