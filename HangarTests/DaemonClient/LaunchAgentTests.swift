//
//  LaunchAgentTests.swift
//  HangarTests
//

import Foundation
import ServiceManagement
import Testing
@testable import Hangar
@testable import HangarRelay

/// The launch agent that is a build's daemon, as far as a test may go: its label, the
/// file that describes it inside the built app, and what the system's statuses and
/// errors mean to Hangar. No agent is registered, unregistered or started here, and
/// no object of the system's service management is made.
struct LaunchAgentTests {
    // MARK: The label

    @Test func eachBuildOfTheAppHasAnAgentOfItsOwnNamedAfterItsBundleIdentifier() {
        #expect(SessionBuild(bundleIdentifier: "com.secfolder.Hangar").launchAgentLabel == "com.secfolder.Hangar.daemon")
        #expect(SessionBuild(bundleIdentifier: "com.secfolder.Hangar.debug").launchAgentLabel == "com.secfolder.Hangar.debug.daemon")
        #expect(SessionBuild.release.launchAgentPlistName == "com.secfolder.Hangar.daemon.plist")
        #expect(SessionBuild.debug.launchAgentPlistName == "com.secfolder.Hangar.debug.daemon.plist")
    }

    /// The tests' label is one no build of the app has a file for: there is no such
    /// agent to register.
    @Test func testsLabelNamesNoAgentTheAppHolds() {
        let names = (try? FileManager.default.contentsOfDirectory(atPath: Self.agentsFolder.path)) ?? []

        #expect(SessionBuild.tests.launchAgentLabel == "com.secfolder.Hangar.tests.daemon")
        #expect(!names.contains(SessionBuild.tests.launchAgentPlistName))
    }

    // MARK: The file in the app

    private static let agentsFolder = Bundle.main.bundleURL.appending(path: "Contents/Library/LaunchAgents")

    /// The app holds the file of its own build and no other: a debug build that
    /// carried the release build's agent could register that one.
    @Test func builtAppHoldsTheAgentOfItsOwnBuildAndNoOther() throws {
        let build = SessionBuild.ofThisApp
        let names = try FileManager.default.contentsOfDirectory(atPath: Self.agentsFolder.path)

        #expect(names == [build.launchAgentPlistName])
    }

    /// What the file says is what the system then runs: this app's own program,
    /// with `daemon`, under the label the app registers and looks for.
    @Test func agentInTheBuiltAppRunsTheAppsOwnProgramAsItsDaemon() throws {
        let identifier = try #require(Bundle.main.bundleIdentifier)
        let build = SessionBuild(bundleIdentifier: identifier)
        let file = Self.agentsFolder.appending(path: build.launchAgentPlistName)
        let read = try PropertyListSerialization.propertyList(from: try Data(contentsOf: file), format: nil)
        let agent = try #require(read as? [String: Any])
        let program = try #require(Bundle.main.executableURL)

        #expect(agent["Label"] as? String == identifier + ".daemon")
        #expect(agent["Label"] as? String == build.launchAgentLabel)
        #expect(agent["BundleProgram"] as? String == "Contents/MacOS/" + program.lastPathComponent)
        #expect(agent["ProgramArguments"] as? [String] == [program.lastPathComponent, ProgramMode.daemonWord])
        #expect(agent["AssociatedBundleIdentifiers"] as? [String] == [identifier])
        #expect(agent["RunAtLoad"] as? Bool == true)
        #expect(agent["KeepAlive"] as? [String: Bool] == ["SuccessfulExit": false])
        #expect(agent["ProcessType"] as? String == "Interactive")
        #expect(agent["AbandonProcessGroup"] as? Bool == true)
        // Where a launch agent's own output would go: nowhere. Its log is the system's.
        #expect(agent["StandardErrorPath"] == nil)
        #expect(agent["StandardOutPath"] == nil)
    }

    /// What the daemon is started with is a command line the program reads as the
    /// daemon of its build.
    @Test func agentsArgumentsAreReadAsTheDaemonOfThisBuild() {
        #expect(ProgramMode(arguments: ["Hangar", "daemon"]) == .daemon(socket: nil))
    }

    // MARK: The system's statuses and errors

    @Test(arguments: [
        (SMAppService.Status.notRegistered, LaunchAgentStatus.notRegistered),
        // What the system says before the first registration.
        (.notFound, .notRegistered),
        (.enabled, .enabled),
        (.requiresApproval, .requiresApproval),
    ])
    func systemsStatusIsReadAsWhereTheAgentStands(status: SMAppService.Status, expected: LaunchAgentStatus) {
        #expect(LaunchAgentStatus(status) == expected)
    }

    @Test func statusIsPrintedInWords() {
        #expect(LaunchAgentStatus.notRegistered.words == "not registered")
        #expect(LaunchAgentStatus.enabled.words == "enabled")
        #expect(LaunchAgentStatus.requiresApproval.words == "requires approval")
    }

    @Test func systemsErrorsAreToldApartByWhatTheAppDoesAboutThem() {
        let already = NSError(domain: SMAppServiceErrorDomain, code: kSMErrorAlreadyRegistered)
        let denied = NSError(domain: SMAppServiceErrorDomain, code: kSMErrorLaunchDeniedByUser, userInfo: [NSLocalizedDescriptionKey: "Not allowed."])
        let other = NSError(domain: SMAppServiceErrorDomain, code: kSMErrorInvalidSignature, userInfo: [NSLocalizedDescriptionKey: "The signature is not valid."])

        #expect(LaunchAgentError(already) == .alreadyRegistered)
        #expect(LaunchAgentError(denied) == .deniedByThePerson(reason: "Not allowed. (\(SMAppServiceErrorDomain) \(kSMErrorLaunchDeniedByUser))"))
        #expect(LaunchAgentError(other) == .failed(reason: "The signature is not valid. (\(SMAppServiceErrorDomain) \(kSMErrorInvalidSignature))"))
    }

    /// With Hangar turned off under Background App Activity, the system refuses to
    /// register an agent it does not have with "Operation not permitted", code 1,
    /// and not with the code it has a name for (seen on macOS 27.2). The agent is
    /// not registered then, and the system's words are kept for the log.
    @Test func registrationThatIsNotPermittedIsToldApartWithTheSystemsWords() {
        let notPermitted = NSError(domain: SMAppServiceErrorDomain, code: 1, userInfo: [NSLocalizedDescriptionKey: "Operation not permitted"])
        let error = LaunchAgentError(notPermitted)

        #expect(error == .notPermitted(reason: "Operation not permitted (\(SMAppServiceErrorDomain) 1)"))
        #expect(error.message.hasSuffix("Operation not permitted (\(SMAppServiceErrorDomain) 1)"))
        #expect(Int(EPERM) == 1)
    }

    /// A code is read only in the service management's own domain: the same number
    /// from elsewhere means something else, and is no reason to carry on.
    @Test func sameCodeFromAnotherDomainIsAFailureLikeAnyOther() {
        let elsewhere = NSError(domain: NSPOSIXErrorDomain, code: kSMErrorAlreadyRegistered, userInfo: [NSLocalizedDescriptionKey: "Bad address"])
        let denied = NSError(domain: NSCocoaErrorDomain, code: kSMErrorLaunchDeniedByUser, userInfo: [NSLocalizedDescriptionKey: "No."])
        let notPermitted = NSError(domain: NSPOSIXErrorDomain, code: Int(EPERM), userInfo: [NSLocalizedDescriptionKey: "Operation not permitted"])

        #expect(LaunchAgentError(elsewhere) == .failed(reason: "Bad address (\(NSPOSIXErrorDomain) \(kSMErrorAlreadyRegistered))"))
        #expect(LaunchAgentError(denied) == .failed(reason: "No. (\(NSCocoaErrorDomain) \(kSMErrorLaunchDeniedByUser))"))
        #expect(LaunchAgentError(notPermitted) == .failed(reason: "Operation not permitted (\(NSPOSIXErrorDomain) 1)"))
    }

    // MARK: The fake

    @Test func fakeAgentIsEnabledOnceItWasRegisteredAndGoneOnceItWasUnregistered() async throws {
        let agent = FakeLaunchAgent()

        #expect(agent.status == .notRegistered)

        try agent.register()

        #expect(agent.status == .enabled)

        try await agent.unregister()

        #expect(agent.status == .notRegistered)
        #expect(agent.calls == [.register, .unregister])
    }
}
