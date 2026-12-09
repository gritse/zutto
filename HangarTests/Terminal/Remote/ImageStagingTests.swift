//
//  ImageStagingTests.swift
//  HangarTests
//

import Foundation
import Testing
@testable import Hangar
@testable import HangarRelay
@testable import HangarRelayTestSupport

/// An image pasted into a tab on another machine, kept there by the line
/// `SSHCommandLine.stageImage` runs: `ssh` is `LinkSSH`, which runs that line with
/// `/bin/sh` on this Mac, in a home folder of the test's own, whose `TMPDIR` is in it.
@Suite(.serialized)
@MainActor
final class ImageStagingTests {
    private static let machine = RemoteMachine.sampleMac(name: "Work")

    private let home: TemporaryFolder
    private let ssh: LinkSSH
    private let connections: SSHConnections

    init() throws {
        home = try TemporaryFolder()

        let ssh = LinkSSH(home: home.url.path, agentSocket: "", catalog: "")

        try FileManager.default.createDirectory(atPath: ssh.temporary, withIntermediateDirectories: true)

        let commands = SSHCommandLine(
            controlPath: SSHControlPath(folder: home.url.path + "/hangar-ssh", name: "0123456789abcdef"),
            destination: Self.machine.destination,
            keepsAlive: true
        )

        self.ssh = ssh
        connections = SSHConnections(ssh: ssh) { _ in commands }
    }

    private var folder: String {
        ssh.temporary + "/hangar-images-\(getuid())"
    }

    private static let picture = Data("not really a PNG, but bytes all the same\n\0\u{1}".utf8)

    private func permissions(of path: String) throws -> Int {
        try FileManager.default.attributesOfItem(atPath: path)[.posixPermissions] as? Int ?? -1
    }

    private func stage(_ image: PastedImage) async -> Result<String, ImageStagingError> {
        do {
            return .success(try await connections.stage(image, on: Self.machine))
        } catch {
            return .failure(error)
        }
    }

    private var sentAnything: Bool {
        ssh.calls.contains { if case .runReading = $0 { true } else { false } }
    }

    @Test func thePictureIsKeptInAFolderOnlyTheAccountReadsAndItsPathPrinted() async throws {
        let path = try await stage(.data(Self.picture)).get()

        #expect(path.hasPrefix(folder + "/image-"))
        #expect(path.hasSuffix(".png"))
        #expect(!path.contains(" "))
        #expect(FileManager.default.contents(atPath: path) == Self.picture)
        #expect(try permissions(of: path) == 0o600)
        #expect(try permissions(of: folder) == 0o700)
    }

    @Test func aFileIsSentWithItsExtensionInLowercase() async throws {
        let file = home.url.appending(path: "Screen Shot.JPG")

        try Self.picture.write(to: file)

        let path = try await stage(.file(path: file.path)).get()

        #expect(path.hasSuffix(".jpg"))
        #expect(FileManager.default.contents(atPath: path) == Self.picture)
    }

    @Test func twoImagesAreTwoFiles() async throws {
        let first = try await stage(.data(Self.picture)).get()
        let second = try await stage(.data(Data("second".utf8))).get()

        #expect(first != second)
        #expect(FileManager.default.contents(atPath: first) == Self.picture)
    }

    @Test func aFolderThatOthersCouldReadIsMadeTheAccountsAlone() async throws {
        try FileManager.default.createDirectory(atPath: folder, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o755])

        _ = try await stage(.data(Self.picture)).get()

        #expect(try permissions(of: folder) == 0o700)
    }

    @Test func aFolderThatIsALinkIsRefusedAndNothingIsKept() async throws {
        let elsewhere = home.url.appending(path: "elsewhere").path

        try FileManager.default.createDirectory(atPath: elsewhere, withIntermediateDirectories: true)
        try FileManager.default.createSymbolicLink(atPath: folder, withDestinationPath: elsewhere)

        let result = await stage(.data(Self.picture))

        guard case .failure(.failed(let reason)) = result else {
            Issue.record("Expected a failure, got \(result)")

            return
        }

        #expect(reason.contains("is a link"))
        #expect(try FileManager.default.contentsOfDirectory(atPath: elsewhere).isEmpty)
    }

    @Test func imagesOlderThanADayAreRemovedAndYoungerOnesKept() async throws {
        try FileManager.default.createDirectory(atPath: folder, withIntermediateDirectories: true)

        let old = folder + "/image-old.png"
        let young = folder + "/image-young.png"
        let other = folder + "/notes.txt"

        for path in [old, young, other] {
            FileManager.default.createFile(atPath: path, contents: Self.picture)
        }

        try FileManager.default.setAttributes([.modificationDate: Date.now.addingTimeInterval(-25 * 3600)], ofItemAtPath: old)
        try FileManager.default.setAttributes([.modificationDate: Date.now.addingTimeInterval(-23 * 3600)], ofItemAtPath: young)
        try FileManager.default.setAttributes([.modificationDate: Date.now.addingTimeInterval(-25 * 3600)], ofItemAtPath: other)

        _ = try await stage(.data(Self.picture)).get()

        #expect(!FileManager.default.fileExists(atPath: old))
        #expect(FileManager.default.fileExists(atPath: young))
        #expect(FileManager.default.fileExists(atPath: other))
    }

    @Test func aPictureOverTheLimitIsNotSent() async {
        let result = await stage(.data(Data(count: PastedImage.byteLimit + 1)))

        #expect(result == .failure(.tooLarge))
        #expect(!sentAnything)
    }

    @Test func aPictureAtTheLimitIsSent() async throws {
        let path = try await stage(.data(Data(count: PastedImage.byteLimit))).get()

        #expect(try FileManager.default.attributesOfItem(atPath: path)[.size] as? Int == PastedImage.byteLimit)
    }

    @Test func aFileOverTheLimitIsNotReadNorSent() async throws {
        let file = home.url.appending(path: "huge.png")

        FileManager.default.createFile(atPath: file.path, contents: nil)

        let handle = try FileHandle(forWritingTo: file)

        try handle.truncate(atOffset: UInt64(PastedImage.byteLimit + 1))
        try handle.close()

        #expect(await stage(.file(path: file.path)) == .failure(.tooLarge))
        #expect(!sentAnything)
    }

    @Test func aFileThatIsGoneIsUnreadable() async {
        let result = await stage(.file(path: home.url.appending(path: "gone.png").path))

        guard case .failure(.unreadable) = result else {
            Issue.record("Expected an unreadable file, got \(result)")

            return
        }

        #expect(!sentAnything)
    }

    @Test func whatTheMachineSaidLastIsTheReasonItFailed() {
        let run = ProcessRun(status: 74, output: Data(), errors: Data("sh: 1: cannot create\nno space left on device\n".utf8))

        #expect(SSHCommandLine.stagedPath(from: run) == .failure(.failed(reason: "no space left on device")))
    }

    @Test func aMachineThatPrintsNoPathFails() {
        let run = ProcessRun(status: 0, output: Data("Welcome!\n".utf8), errors: Data())

        #expect(SSHCommandLine.stagedPath(from: run) == .failure(.failed(reason: "the machine did not say where it kept the image")))
    }
}
