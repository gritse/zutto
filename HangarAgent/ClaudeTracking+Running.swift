//
//  ClaudeTracking+Running.swift
//  Hangar Agent
//

import Foundation
import HangarRelay

// The Claude Code sessions that run on this Mac, for an import (`claude_sessions`):
// `claude` is found as the app finds it with no Claude Code at hand, and asked as a
// session's tracking asks it (`ProgramOutput`: its own process group, a time limit,
// killed when the look is cancelled).

extension ClaudeTracking {
    func running() async -> Result<[CatalogClaudeSession], ProgramListingFailure> {
        guard let executable = findExecutable() else {
            return .failure(.notFound)
        }

        // A `claude` that could not start, for want of the `node` it runs on for
        // example, prints nothing where the list should be.
        guard let output = await Self.listing(by: executable, within: listingLimit), !output.isEmpty,
            let running = ClaudeCodeProgram.running(in: output)
        else {
            return .failure(.noAnswer)
        }

        return .success(running)
    }
}
