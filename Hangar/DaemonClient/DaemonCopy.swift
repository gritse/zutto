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
/// name begins with a dot, where the quarantine of a Hangar that was downloaded is
/// taken off every file (`ditto --noqtn` keeps it), and which is then renamed to the
/// copy's: a copy that was cut short is never at a copy's place, and two apps that
/// copy at once leave one copy. One that was cut short with the app leaves its folder
/// with the dot behind, which the clean-up takes away (`unfinishedPrefix`).
///
/// A copy that is there is taken only when it is the agent's build: one whose files
/// were damaged, or a folder that lost its bundle and kept its launch agent's file, is
/// removed and copied again, unless a process runs from it.
nonisolated enum DaemonCopy {
    /// How long `ditto` has to copy the agent.
    static let copyTimeout = Duration.seconds(60)

    /// What the name of a folder a copy is being made in begins with, before a UUID.
    static func unfinishedPrefix(of agent: ProgramBuild) -> String {
        "." + agent.text + "-"
    }

    /// Copies the agent at `source` into its place, unless a sound copy is there.
    ///
    /// - Parameter isInUse: Whether a process runs from the copy's folder: one that
    ///   is not sound is then left as it is, and the copy fails.
    static func make(_ place: DaemonPlace, from source: String, isInUse: (DaemonPlace) -> Bool) async throws(DaemonJobError) {
        let files = FileManager.default

        if files.fileExists(atPath: place.folder) {
            guard ProgramBuild(bundle: place.bundle) != place.agent else {
                return
            }

            guard !isInUse(place) else {
                throw .copy(reason: "the copy at \(place.folder) is not the agent's build, and a process runs from it")
            }

            do {
                try files.removeItem(atPath: place.folder)
            } catch {
                throw .copy(reason: "the copy at \(place.folder) is not the agent's build, and cannot be removed: \(error.localizedDescription)")
            }
        }

        let temporary = place.agents + "/" + unfinishedPrefix(of: place.agent) + UUID().uuidString

        do {
            try files.createDirectory(atPath: temporary, withIntermediateDirectories: true)
        } catch {
            throw .copy(reason: error.localizedDescription)
        }

        defer {
            try? files.removeItem(atPath: temporary)
        }

        try await ditto(source, to: temporary + "/" + DaemonPlace.bundleName)
        removeQuarantine(in: temporary)

        guard rename(temporary, place.folder) == 0 else {
            let failure = errno

            // Another app made the same copy meanwhile.
            guard ProgramBuild(bundle: place.bundle) == place.agent else {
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
    /// The sessions it started are not ended with it. The copy that keeps the
    /// catalog has this file copied into `~/Library/LaunchAgents` as it is, and is
    /// started at login by it (`LoginJob`).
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

    /// Takes the quarantine off a folder and everything in it: the system asks
    /// nothing of a copy the app made itself.
    private static func removeQuarantine(in folder: String) {
        let paths = FileManager.default.enumerator(atPath: folder).map { $0.compactMap { $0 as? String } } ?? []

        for path in [folder] + paths.map({ folder + "/" + $0 }) {
            removexattr(path, quarantine, XATTR_NOFOLLOW)
        }
    }

    /// The extended attribute the system marks a downloaded file with.
    private static let quarantine = "com.apple.quarantine"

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
