//
//  SystemDaemonJobs.swift
//  Hangar
//

import Foundation
import HangarRelay

/// The copies of Hangar Agent in Application Support, and their launch agents as
/// `launchctl` has them in the person's login session (`gui/<uid>`).
///
/// Not the system's service management: it only runs a program inside the app that
/// asks, which an update replaces. A copy outside the app stays where it is while its
/// sessions run, as Local Network wants of a process it lets through.
///
/// A launch that hosts the unit tests is handed a fake, and should it get here all the
/// same, `launchctl` is not run.
final class SystemDaemonJobs: DaemonJobManaging {
    /// Hangar Agent inside this app, which is copied.
    let source: String

    /// Hangar's build, whose copies these are.
    let build: SessionBuild

    /// The folder the copies are in.
    let agents: String

    /// How long `launchctl` has to end.
    private static let launchctlTimeout = Duration.seconds(10)

    init(source: String, build: SessionBuild, agents: String) {
        self.source = source
        self.build = build
        self.agents = agents
    }

    /// The person's login session, where the launch agents are.
    private var domain: String {
        "gui/\(getuid())"
    }

    func isLoaded(_ place: DaemonPlace) async -> Bool {
        (try? await launchctl(["print", domain + "/" + place.label])) != nil
    }

    func install(_ place: DaemonPlace) async throws(DaemonJobError) {
        try refuseInTests()
        try await DaemonCopy.make(place, from: source)
        try DaemonCopy.writeJob(of: place)
        try await launchctl(["bootstrap", domain, place.plist])
    }

    func kickstart(_ place: DaemonPlace) async throws(DaemonJobError) {
        try refuseInTests()
        try await launchctl(["kickstart", "-k", domain + "/" + place.label])
    }

    func bootout(_ place: DaemonPlace) async throws(DaemonJobError) {
        try refuseInTests()
        try await launchctl(["bootout", domain + "/" + place.label])
    }

    func copies() -> [DaemonPlace] {
        let names = (try? FileManager.default.contentsOfDirectory(atPath: agents)) ?? []

        return names.filter(ProgramBuild.isBuild).sorted().map { name in
            DaemonPlace(build: build, agent: ProgramBuild(text: name), agents: agents)
        }
    }

    func isRunning(from place: DaemonPlace) -> Bool {
        let folder = URL(fileURLWithPath: place.folder).resolvingSymlinksInPath().path

        return ProgramProcesses.isAnyRunning(inside: folder)
    }

    func remove(_ place: DaemonPlace) throws(DaemonJobError) {
        do {
            try FileManager.default.removeItem(atPath: place.folder)
        } catch {
            throw .removal(reason: error.localizedDescription)
        }
    }

    /// Runs `launchctl`, and fails with what it said when it did not end well.
    @discardableResult
    private func launchctl(_ arguments: [String]) async throws(DaemonJobError) -> ProcessRun {
        let run: ProcessRun

        do throws(ProcessRunError) {
            run = try await ProcessRunner.result(of: "/bin/launchctl", arguments: arguments, environment: [:], timeout: Self.launchctlTimeout)
        } catch {
            throw .launchctl(reason: error.message)
        }

        guard run.status == EXIT_SUCCESS else {
            let said = String(decoding: run.errors + run.output, as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines)

            throw .launchctl(reason: "launchctl \(arguments[0]) ended with status \(run.status): \(said.prefix(300))")
        }

        return run
    }

    private func refuseInTests() throws(DaemonJobError) {
        guard !ProcessInfo.processInfo.isRunningTests else {
            throw .launchctl(reason: "a launch that hosts the unit tests starts no launch agent")
        }
    }
}
