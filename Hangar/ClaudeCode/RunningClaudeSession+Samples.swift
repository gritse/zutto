//
//  RunningClaudeSession+Samples.swift
//  Hangar
//

import Foundation

// Ready-made running sessions for previews and tests.
//
// Not inside `#if DEBUG`: previews are compiled in release builds too.

nonisolated extension RunningClaudeSession {
    /// A session with a made-up id that ends in `number`, run by process `number`.
    static func sample(
        _ number: Int,
        folder: String = "/Users/me/src",
        name: String? = nil,
        isBusy: Bool = false
    ) -> RunningClaudeSession {
        RunningClaudeSession(
            id: sampleID(number),
            pid: Int32(number),
            folder: folder,
            name: name,
            isBusy: isBusy,
            startedAt: Date(timeIntervalSince1970: 1_795_794_000)
        )
    }

    /// The id of `sample(number)`: a UUID, as every id of Claude Code is.
    static func sampleID(_ number: Int) -> String {
        "b7300cd9-e472-49ee-bd42-" + String(format: "%012d", number)
    }
}
