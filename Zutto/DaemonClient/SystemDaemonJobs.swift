//
//  SystemDaemonJobs.swift
//  Zutto
//

import Foundation
import os
import ZuttoRelay

/// The copies of Zutto Agent in Application Support, and their launch agents as
/// `launchctl` has them in the person's login session (`gui/<uid>`).
///
/// Not the system's service management: it only runs a program inside the app that
/// asks, which an update replaces. A copy outside the app stays where it is while its
/// sessions run, as Local Network wants of a process it lets through.
///
/// A launch that hosts the unit tests is handed a fake, and should it get here all the
/// same, `launchctl` is not run and no copy in Application Support is touched. A test
/// of this class hands it a folder of its own and a `launchctl` that runs nothing.
final class SystemDaemonJobs: DaemonJobManaging {
    /// Runs `launchctl` with these arguments, and fails with what it said when it
    /// did not end well.
    typealias Launchctl = ([String]) async throws(DaemonJobError) -> Void

    /// Zutto Agent inside this app, which is copied.
    let source: String

    /// Zutto's build, whose copies these are.
    let build: SessionBuild

    /// The folder the copies are in.
    let agents: String

    /// The folder of the launch agents that start at login (`LoginJob`).
    let loginJobs: String

    let logger = Logger(subsystem: "com.secfolder.Zutto", category: "Daemon")

    private let launchctl: Launchctl

    /// How long a launch agent that was booted out is waited for to be gone.
    private let bootoutWait: Duration

    /// How long `launchctl` has to end.
    private static let launchctlTimeout = Duration.seconds(10)

    /// - Parameters:
    ///   - launchctl: Runs `launchctl`. A test hands in one that runs nothing.
    ///   - bootoutWait: How long a launch agent that was booted out is waited for
    ///     to be gone. A test shortens it.
    ///   - loginJobs: The folder of the login jobs. A test hands in one of its own.
    init(
        source: String,
        build: SessionBuild,
        agents: String,
        launchctl: @escaping Launchctl = SystemDaemonJobs.launchctl,
        bootoutWait: Duration = .seconds(5),
        loginJobs: String = LoginJob.usualFolder
    ) {
        self.source = source
        self.build = build
        self.agents = agents
        self.loginJobs = loginJobs
        self.launchctl = launchctl
        self.bootoutWait = bootoutWait
    }

    /// The person's login session, where the launch agents are.
    private var domain: String {
        "gui/\(getuid())"
    }

    func isLoaded(_ place: DaemonPlace) async -> Bool {
        await isLoaded(label: place.label)
    }

    /// Copies the agent unless a sound copy is there, writes its launch agent's
    /// file and bootstraps it. A bootstrap that fails while the system has the
    /// launch agent all the same is no failure: another Zutto with the same agent
    /// loaded it, or it was loaded since it was looked at.
    func install(_ place: DaemonPlace) async throws(DaemonJobError) {
        try refuseInTests()
        try await DaemonCopy.make(place, from: source, isInUse: isRunning(from:))
        try DaemonCopy.writeJob(of: place)

        do {
            try await launchctl(["bootstrap", domain, place.plist])
        } catch {
            guard await isLoaded(place) else {
                throw error
            }

            logger.notice("Zutto Agent's launch agent was loaded already: \(place.label, privacy: .public)")
        }
    }

    func kickstart(_ place: DaemonPlace) async throws(DaemonJobError) {
        try await launchctl(["kickstart", "-k", domain + "/" + place.label])
    }

    /// Boots a launch agent out, and waits until the system has it no more, for a
    /// while: `launchctl` may end before it is gone, and bootstrapping it meanwhile
    /// fails.
    func bootout(_ place: DaemonPlace) async throws(DaemonJobError) {
        try await bootout(label: place.label)
    }

    func copies() -> [DaemonPlace] {
        let names = (try? FileManager.default.contentsOfDirectory(atPath: agents)) ?? []

        return names.filter(ProgramBuild.isBuild).sorted().map { name in
            DaemonPlace(build: build, agent: ProgramBuild(text: name), agents: agents)
        }
    }

    func isRunning(from place: DaemonPlace) -> Bool {
        ProgramProcesses.isAnyRunning(inside: place.folder)
    }

    func order(of place: DaemonPlace) -> AgentOrder? {
        AgentOrder.of(bundle: place.bundle)
    }

    func remove(_ place: DaemonPlace) throws(DaemonJobError) {
        try refuseInTests()

        do {
            try FileManager.default.removeItem(atPath: place.folder)
        } catch {
            throw .removal(reason: error.localizedDescription)
        }

        LoginJob.remove(label: place.label, in: loginJobs)
    }

    func removeLoginJobs() {
        guard (try? refuseInTests()) != nil else {
            return
        }

        for file in LoginJob.files(prefix: build.agentLabelPrefix, in: loginJobs) {
            try? FileManager.default.removeItem(atPath: file)
            logger.notice("Zutto Agent no longer starts at login: \(file, privacy: .public)")
        }
    }

    /// A copy's login job in the folder of those that start at login.
    private func loginJob(of place: DaemonPlace) -> LoginJob {
        LoginJob.ofCopy(bundle: place.bundle, build: place.agent, of: build, in: loginJobs)
    }

    func hasLoginJob(_ place: DaemonPlace) -> Bool {
        loginJob(of: place).isThere
    }

    func putLoginJob(of place: DaemonPlace) throws(DaemonJobError) {
        try refuseInTests()

        do throws(LoginJob.Failure) {
            try loginJob(of: place).put()
        } catch {
            throw .loginJob(reason: "\(error)")
        }
    }

    func isLoaded(label: String) async -> Bool {
        (try? await launchctl(["print", domain + "/" + label])) != nil
    }

    func bootout(label: String) async throws(DaemonJobError) {
        try await launchctl(["bootout", domain + "/" + label])

        let deadline = ContinuousClock.now + bootoutWait

        while await isLoaded(label: label) {
            guard ContinuousClock.now < deadline else {
                throw .launchctl(reason: "\(label) is still loaded after it was booted out")
            }

            try? await Task.sleep(for: .milliseconds(100))
        }
    }

    /// Runs `launchctl`, and fails with what it said when it did not end well. A
    /// launch that hosts the unit tests never runs it.
    static func launchctl(_ arguments: [String]) async throws(DaemonJobError) {
        guard !ProcessInfo.processInfo.isRunningTests else {
            throw .launchctl(reason: "a launch that hosts the unit tests runs no launchctl")
        }

        let run: ProcessRun

        do throws(ProcessRunError) {
            run = try await ProcessRunner.result(of: "/bin/launchctl", arguments: arguments, environment: [:], timeout: launchctlTimeout)
        } catch {
            throw .launchctl(reason: error.message)
        }

        guard run.status == EXIT_SUCCESS else {
            let said = String(decoding: run.errors + run.output, as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines)

            throw .launchctl(reason: "launchctl \(arguments[0]) ended with status \(run.status): \(said.prefix(300))")
        }
    }

    /// A launch that hosts the unit tests touches no copy in Application Support,
    /// and no login job of the person's: only those in a folder a test made.
    func refuseInTests() throws(DaemonJobError) {
        let isPersons = agents.hasPrefix(URL.applicationSupportDirectory.path + "/") || loginJobs == LoginJob.usualFolder

        guard !ProcessInfo.processInfo.isRunningTests || !isPersons else {
            throw .copy(reason: "a launch that hosts the unit tests touches no copy in Application Support")
        }
    }
}
