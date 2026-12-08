//
//  DaemonPlaceTests.swift
//  HangarTests
//

import Foundation
import Testing
@testable import Hangar
@testable import HangarRelay
@testable import HangarRelayTestSupport

/// Where a copy of Hangar Agent goes, what its launch agent is called and what it is
/// told to run, and that a copy keeps the agent's build. A copy is made in a folder of
/// the test's own; no test bootstraps a launch agent.
@MainActor
struct DaemonPlaceTests {
    private static let build = ProgramBuild(text: "bc945e6c102b83b836e3e92d5a008b9c773810b5")

    /// Hangar Agent inside the app the tests run in.
    private static var agentInTheApp: String {
        Bundle.main.bundlePath + "/" + DaemonProgram.bundleInApp
    }

    /// Where the agent in the app goes, in a folder of the test's own.
    private static func placeOfTheAgent(in folder: TemporaryFolder) throws -> DaemonPlace {
        let build = try #require(ProgramBuild(bundle: agentInTheApp))

        return DaemonPlace(build: .tests, agent: build, agents: folder.url.path + "/Agents")
    }

    @Test func copyOfABuildIsInItsOwnFolderWithItsLaunchAgentsFile() {
        let support = URL(fileURLWithPath: "/Users/me/Library/Application Support")
        let place = DaemonPlace(build: .release, agent: Self.build, agents: DaemonPlace.agentsFolder(of: .release, in: support))
        let folder = "/Users/me/Library/Application Support/Hangar/Agents/bc945e6c102b83b836e3e92d5a008b9c773810b5"

        #expect(place.folder == folder)
        #expect(place.bundle == folder + "/Hangar Agent.app")
        #expect(place.executable == folder + "/Hangar Agent.app/Contents/MacOS/Hangar Agent")
        #expect(place.label == "com.secfolder.Hangar.agent.bc945e6c102b83b836e3e92d5a008b9c773810b5")
        #expect(place.plist == folder + "/com.secfolder.Hangar.agent.bc945e6c102b83b836e3e92d5a008b9c773810b5.plist")
    }

    /// A debug build keeps its copies and launch agents apart, as it keeps its
    /// sessions.
    @Test func debugBuildHasCopiesAndLabelsOfItsOwn() {
        let support = URL(fileURLWithPath: "/Users/me/Library/Application Support")
        let place = DaemonPlace(build: .debug, agent: Self.build, agents: DaemonPlace.agentsFolder(of: .debug, in: support))

        #expect(place.folder == "/Users/me/Library/Application Support/Hangar.debug/Agents/bc945e6c102b83b836e3e92d5a008b9c773810b5")
        #expect(place.label == "com.secfolder.Hangar.debug.agent.bc945e6c102b83b836e3e92d5a008b9c773810b5")
        #expect(place.socket == DaemonSocket.path(of: .debug, agent: Self.build))
    }

    /// The label is Hangar Agent's bundle identifier with the build: the built
    /// agent's identifier is the one the label begins with.
    @Test func labelBeginsWithTheBuiltAgentsBundleIdentifier() throws {
        let agent = try #require(Bundle(path: Self.agentInTheApp))
        let identifier = try #require(agent.bundleIdentifier)

        #expect(SessionBuild.ofThisApp.agentLabelPrefix == identifier + ".")
        #expect(identifier.hasSuffix(".agent"))
    }

    @Test func launchAgentRunsTheCopysProgramAsTheDaemonAndStartsItAgainAfterAFailure() {
        let place = DaemonPlace(build: .release, agent: Self.build, agents: "/a")
        let job = DaemonCopy.job(of: place)

        #expect(job["Label"] as? String == place.label)
        #expect(job["ProgramArguments"] as? [String] == [place.executable, "daemon"])
        #expect(job["RunAtLoad"] as? Bool == true)
        #expect(job["KeepAlive"] as? [String: Bool] == ["SuccessfulExit": false])
        #expect(job["ProcessType"] as? String == "Interactive")
        #expect(job["AbandonProcessGroup"] as? Bool == true)
        // Where a launch agent's own output would go: nowhere. Its log is the system's.
        #expect(job["StandardErrorPath"] == nil)
        #expect(job["StandardOutPath"] == nil)
    }

    /// The copy is the agent with its signature: it is the same build, and its
    /// launch agent's file is written beside it.
    @Test func copyOfTheAgentKeepsItsBuildAndHasItsJobBesideIt() async throws {
        let folder = try TemporaryFolder()
        let build = try #require(ProgramBuild(bundle: Self.agentInTheApp))
        let place = DaemonPlace(build: .tests, agent: build, agents: folder.url.path + "/Agents")

        try await DaemonCopy.make(place, from: Self.agentInTheApp, isInUse: { _ in false })
        try DaemonCopy.writeJob(of: place)

        #expect(ProgramBuild(bundle: place.bundle) == build)
        #expect(FileManager.default.isExecutableFile(atPath: place.executable))

        let read = try PropertyListSerialization.propertyList(from: Data(contentsOf: URL(fileURLWithPath: place.plist)), format: nil)

        #expect((read as? [String: Any])?["Label"] as? String == place.label)
        // Nothing half made is left beside it.
        #expect(try FileManager.default.contentsOfDirectory(atPath: place.agents) == [build.text])
    }

    /// A copy of the agent's build that is there is kept as it is.
    @Test func soundCopyThatIsThereIsNotMadeAgain() async throws {
        let folder = try TemporaryFolder()
        let place = try Self.placeOfTheAgent(in: folder)
        let mark = place.folder + "/mark"

        try await DaemonCopy.make(place, from: Self.agentInTheApp, isInUse: { _ in false })
        try Data("kept".utf8).write(to: URL(fileURLWithPath: mark))
        try await DaemonCopy.make(place, from: Self.agentInTheApp, isInUse: { _ in false })

        #expect(FileManager.default.fileExists(atPath: mark))
    }

    /// A copy whose program is gone is not the agent's build any more: it is
    /// removed and copied again.
    @Test func damagedCopyIsCopiedAgain() async throws {
        let folder = try TemporaryFolder()
        let place = try Self.placeOfTheAgent(in: folder)

        try await DaemonCopy.make(place, from: Self.agentInTheApp, isInUse: { _ in false })
        try FileManager.default.removeItem(atPath: place.executable)
        try await DaemonCopy.make(place, from: Self.agentInTheApp, isInUse: { _ in false })

        #expect(ProgramBuild(bundle: place.bundle) == place.agent)
        #expect(FileManager.default.isExecutableFile(atPath: place.executable))
    }

    /// A folder that lost its bundle and kept its launch agent's file is copied
    /// into anew: the rename would fail on it for good.
    @Test func folderWithNoBundleIsCopiedInto() async throws {
        let folder = try TemporaryFolder()
        let place = try Self.placeOfTheAgent(in: folder)

        try FileManager.default.createDirectory(atPath: place.folder, withIntermediateDirectories: true)
        try DaemonCopy.writeJob(of: place)
        try await DaemonCopy.make(place, from: Self.agentInTheApp, isInUse: { _ in false })

        #expect(ProgramBuild(bundle: place.bundle) == place.agent)
        #expect(try FileManager.default.contentsOfDirectory(atPath: place.agents) == [place.agent.text])
    }

    /// A copy that is not the agent's build and that a process runs from is left
    /// as it is: Local Network lets that process through only while its program
    /// stays where it is.
    @Test func damagedCopyAProcessRunsFromIsLeftAndTheCopyFails() async throws {
        let folder = try TemporaryFolder()
        let place = DaemonPlace(build: .tests, agent: Self.build, agents: folder.url.path + "/Agents")
        let mark = place.bundle + "/mark"

        try FileManager.default.createDirectory(atPath: place.bundle, withIntermediateDirectories: true)
        try Data("kept".utf8).write(to: URL(fileURLWithPath: mark))

        await #expect(throws: DaemonJobError.self) {
            try await DaemonCopy.make(place, from: Self.agentInTheApp, isInUse: { _ in true })
        }

        #expect(FileManager.default.fileExists(atPath: mark))
    }

    /// A downloaded Hangar is quarantined, and so is the agent inside it: the copy
    /// is not.
    @Test func copyLeavesTheQuarantineOut() async throws {
        let folder = try TemporaryFolder()
        let place = try Self.placeOfTheAgent(in: folder)
        let downloaded = folder.url.path + "/Downloaded/" + DaemonPlace.bundleName
        let quarantine = "com.apple.quarantine"
        let value = "0081;00000000;Safari;"

        try FileManager.default.createDirectory(atPath: folder.url.path + "/Downloaded", withIntermediateDirectories: true)
        try FileManager.default.copyItem(atPath: Self.agentInTheApp, toPath: downloaded)

        for path in [downloaded, DaemonProgram.executable(inBundle: downloaded)] {
            #expect(setxattr(path, quarantine, value, value.utf8.count, 0, 0) == 0)
        }

        try await DaemonCopy.make(place, from: downloaded, isInUse: { _ in false })

        #expect(FileManager.default.isExecutableFile(atPath: place.executable))
        #expect(getxattr(place.bundle, quarantine, nil, 0, 0, 0) == -1)
        #expect(getxattr(place.executable, quarantine, nil, 0, 0, 0) == -1)
    }

    @Test func agentThatCannotBeCopiedIsSaidSoAndLeavesNothing() async throws {
        let folder = try TemporaryFolder()
        let place = DaemonPlace(build: .tests, agent: Self.build, agents: folder.url.path + "/Agents")

        await #expect(throws: DaemonJobError.self) {
            try await DaemonCopy.make(place, from: folder.url.path + "/Nothing.app", isInUse: { _ in false })
        }

        #expect(try FileManager.default.contentsOfDirectory(atPath: place.agents).isEmpty)
    }

    /// The live copies list only folders named by a build: what is being copied,
    /// with its dot, and anything else in the folder is no copy.
    @Test func copiesAreTheFoldersNamedByABuild() throws {
        let folder = try TemporaryFolder()
        let agents = folder.url.path + "/Agents"
        let jobs = SystemDaemonJobs(source: Self.agentInTheApp, build: .tests, agents: agents, loginJobs: folder.url.path + "/LaunchAgents")

        for name in [Self.build.text, "." + Self.build.text + "-1234", "notes", String(repeating: "a", count: 40)] {
            try FileManager.default.createDirectory(atPath: agents + "/" + name, withIntermediateDirectories: true)
        }

        #expect(jobs.copies().map(\.agent.text) == [String(repeating: "a", count: 40), Self.build.text])
        #expect(jobs.copies().allSatisfy { $0.build == .tests && $0.agents == agents })
    }

    /// The agent's own texts for what a program in a session asks: the question
    /// names Hangar Agent, and says it is for a program in a tab.
    @Test func builtAgentSaysWhyAProgramInATabAsks() throws {
        let agent = try #require(Bundle(path: Self.agentInTheApp))
        let keys = [
            "NSLocalNetworkUsageDescription", "NSAppleEventsUsageDescription", "NSMicrophoneUsageDescription",
            "NSCameraUsageDescription", "NSBluetoothAlwaysUsageDescription", "NSDesktopFolderUsageDescription",
            "NSDocumentsFolderUsageDescription", "NSDownloadsFolderUsageDescription", "NSNetworkVolumesUsageDescription",
            "NSRemovableVolumesUsageDescription", "NSContactsUsageDescription", "NSCalendarsUsageDescription",
            "NSCalendarsFullAccessUsageDescription", "NSRemindersUsageDescription", "NSRemindersFullAccessUsageDescription",
            "NSPhotoLibraryUsageDescription", "NSSystemAdministrationUsageDescription",
        ]

        for key in keys {
            let text = try #require(agent.object(forInfoDictionaryKey: key) as? String, "the built agent has no \(key)")

            #expect(text.hasPrefix("A program running in a Hangar tab wants to "))
            #expect(text.hasSuffix("."))
        }

        #expect(agent.object(forInfoDictionaryKey: "LSUIElement") as? Bool == true)
        #expect(agent.object(forInfoDictionaryKey: "CFBundleDisplayName") as? String == "Hangar Agent")
    }
}
