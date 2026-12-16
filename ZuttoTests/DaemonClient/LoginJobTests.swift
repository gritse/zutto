//
//  LoginJobTests.swift
//  ZuttoTests
//

import Testing
@testable import Zutto
@testable import ZuttoRelay

/// The launch agent that starts the copy that keeps the catalog at login, as the app
/// places a copy (`DaemonPlace`): the rest of its tests are Zutto Agent's.
struct LoginJobTests {
    /// The file the agent copies is the one the app writes beside the copy.
    @Test func theCopysFileIsTheOneTheAppWrites() {
        let place = DaemonPlace(build: .debug, agent: ProgramBuild(text: "aaaa"), agents: "/x/Agents")
        let job = LoginJob.ofCopy(bundle: place.bundle, build: place.agent, of: .debug, in: "/x/LaunchAgents")

        #expect(job.copyJob == place.plist)
        #expect(job.file == "/x/LaunchAgents/" + place.label + ".plist")
    }
}
