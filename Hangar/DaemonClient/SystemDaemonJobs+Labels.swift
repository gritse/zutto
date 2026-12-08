//
//  SystemDaemonJobs+Labels.swift
//  Hangar
//

import Foundation
import HangarRelay

// The labels of this build's agents that the system has loaded, as `launchctl list`
// says them: also one whose copy is gone, which only its label still names.

extension SystemDaemonJobs {
    func loadedAgentLabels() async -> [String]? {
        guard !ProcessInfo.processInfo.isRunningTests else {
            return nil
        }

        guard let run = try? await ProcessRunner.result(of: "/bin/launchctl", arguments: ["list"], environment: [:], timeout: .seconds(10)), run.status == EXIT_SUCCESS else {
            return nil
        }

        return Self.labels(inList: String(decoding: run.output, as: UTF8.self), prefix: build.agentLabelPrefix)
    }

    /// The labels in what `launchctl list` printed (a pid or `-`, a status and a
    /// label on each line, apart by tabs) that begin with the prefix, sorted.
    static func labels(inList list: String, prefix: String) -> [String] {
        let labels = list.split(whereSeparator: \.isNewline).compactMap { line -> String? in
            let fields = line.split(separator: "\t")

            guard fields.count == 3, fields[2].hasPrefix(prefix) else {
                return nil
            }

            return String(fields[2])
        }

        return labels.sorted()
    }
}
