//
//  Collected.swift
//  Zutto
//

import Synchronization
import ZuttoSSH

/// What a program printed, gathered by a task of the test's and read by the test
/// while it comes.
final class Collected: Sendable {
    private let bytes = Mutex<[UInt8]>([])
    private let over = Mutex(false)

    /// Reads a program's output until it ends.
    init(_ program: any SSHProgram) {
        Task { [self] in
            for await chunk in program.received {
                bytes.withLock { $0 += chunk }
            }

            over.withLock { $0 = true }
        }
    }

    var count: Int {
        bytes.withLock { $0.count }
    }

    var all: [UInt8] {
        bytes.withLock { $0 }
    }

    var text: String {
        String(decoding: all, as: UTF8.self)
    }

    /// Whether the output ended.
    var isOver: Bool {
        over.withLock { $0 }
    }
}
