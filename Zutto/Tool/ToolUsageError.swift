//
//  ToolUsageError.swift
//  Zutto
//

/// Arguments `zutto` cannot read: a command it does not have, or arguments a command
/// does not take. Said on standard error, with status 2.
nonisolated struct ToolUsageError: Error, Equatable, Sendable {
    let message: String

    init(_ message: String) {
        self.message = message
    }
}
