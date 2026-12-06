//
//  DaemonCopy.swift
//  Hangar
//

import Foundation
import HangarRelay

/// Making a copy of Hangar Agent and the file that describes its launch agent: files
/// alone, which a test does in a folder of its own.
///
/// The agent is copied with `ditto`, which keeps its signature, into a folder whose
/// name begins with a dot, which is then renamed to the copy's: a copy that was cut
/// short is never at a copy's place, and two apps that copy at once leave one copy.
nonisolated enum DaemonCopy {
    /// How long `ditto` has to copy the agent.
    static let copyTimeout = Duration.seconds(60)

    /// Copies the agent at `source` into its place, unless a copy is there already.
    static func make(_ place: DaemonPlace, from source: String) async throws(DaemonJobError) {
        let files = FileManager.default

        guard !files.fileExists(atPath: place.bundle) else {
            return
        }

        let temporary = place.agents + "/." + place.agent.text + "-" + UUID().uuidString

        do {
            try files.createDirectory(atPath: temporary, withIntermediateDirectories: true)
        } catch {
            throw .copy(reason: error.localizedDescription)
        }

        defer {
            try? files.removeItem(atPath: temporary)
        }

        try await ditto(source, to: temporary + "/" + DaemonPlace.bundleName)

        guard rename(temporary, place.folder) == 0 else {
            let failure = errno

            // Another app made the same copy meanwhile.
            guard files.fileExists(atPath: place.bundle) else {
                throw .copy(reason: String(cString: strerror(failure)))
            }

            return
        }
    }

    /// Writes the file that describes a copy's launch agent (`job(of:)`).
    static func writeJob(of place: DaemonPlace) throws(DaemonJobError) {
        do {
            let data = try PropertyListSerialization.data(fromPropertyList: job(of: place), format: .xml, options: 0)

            try data.write(to: URL(fileURLWithPath: place.plist), options: .atomic)
        } catch {
            throw .copy(reason: error.localizedDescription)
        }
    }

    /// What the system is told of a copy's launch agent: run the copy's program as
    /// the daemon, from load on, and again after any end the daemon did not ask for.
    /// The sessions it started are not ended with it.
    static func job(of place: DaemonPlace) -> [String: Any] {
        [
            "Label": place.label,
            "ProgramArguments": [place.executable, DaemonProgram.daemonWord],
            "RunAtLoad": true,
            "KeepAlive": ["SuccessfulExit": false],
            "ProcessType": "Interactive",
            "AbandonProcessGroup": true,
        ]
    }

    /// Copies a bundle with `ditto`.
    private static func ditto(_ source: String, to destination: String) async throws(DaemonJobError) {
        let run: ProcessRun

        do throws(ProcessRunError) {
            run = try await ProcessRunner.result(of: "/usr/bin/ditto", arguments: [source, destination], environment: [:], timeout: copyTimeout)
        } catch {
            throw .copy(reason: error.message)
        }

        guard run.status == EXIT_SUCCESS else {
            let said = String(decoding: run.errors, as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines)

            throw .copy(reason: "ditto ended with status \(run.status): \(said)")
        }
    }
}
