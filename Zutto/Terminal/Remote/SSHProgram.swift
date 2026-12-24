//
//  SSHProgram.swift
//  Zutto
//

import os
import ZuttoRelay

/// A program on a machine as the `ssh` that carries it: its pipes are the transport,
/// and how that `ssh` ended, with what it wrote to standard error, is how the program
/// did.
nonisolated struct SSHProgram: MachineProgram {
    let transport: any WireTransport

    private let child: SessionChild

    /// - Parameter logger: The log the transport writes to, with the process of `ssh`.
    init(_ child: SessionChild, logger: Logger) {
        self.child = child
        transport = DescriptorTransport(reading: child.reading, writing: child.writing, log: .app(logger, process: child.pid))
    }

    func ending(within limit: Duration) async -> (how: RemoteEnding, said: String) {
        await RemoteEnding.of(child, within: limit)
    }
}
