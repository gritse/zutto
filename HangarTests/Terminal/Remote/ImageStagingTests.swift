//
//  ImageStagingTests.swift
//  HangarTests
//

import Foundation
import Testing
@testable import Hangar
@testable import HangarRelay
@testable import HangarRelayTestSupport

/// Images pasted into a tab on another machine, kept there by the line
/// `SSHCommandLine.stageImage` runs: `ssh` is `LinkSSH`, which runs that line with
/// `/bin/sh` on this Mac, in a home folder of the test's own and the environment the
/// test gives it. A `getconf` that knows no Mac's folder makes it a Linux machine.
@Suite(.serialized)
@MainActor
final class ImageStagingTests {
    private static let machine = RemoteMachine.sampleMac(name: "Work")

    private let home: TemporaryFolder
    private let ssh: LinkSSH
    private let commands: SSHCommandLine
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
        self.commands = commands
        connections = SSHConnections(ssh: ssh) { _ in commands }
    }

    private var folder: String {
        canonical(ssh.temporary) + "/hangar-images"
    }

    /// The path as `pwd -P` has it: Foundation's resolving takes `/private` off.
    private func canonical(_ path: String) -> String {
        guard let resolved = realpath(path, nil) else {
            return path
        }

        defer {
            free(resolved)
        }

        return String(cString: resolved)
    }

    private static let picture = Data("not really a PNG, but bytes all the same\n\0\u{1}".utf8)

    private func permissions(of path: String) throws -> Int {
        try FileManager.default.attributesOfItem(atPath: path)[.posixPermissions] as? Int ?? -1
    }

    private func stage(_ images: PastedImage...) async -> Result<[String], ImageStagingError> {
        await stage(all: images)
    }

    private func stage(all images: [PastedImage]) async -> Result<[String], ImageStagingError> {
        do {
            return .success(try await connections.stage(images, on: Self.machine))
        } catch {
            return .failure(error)
        }
    }

    private var sentAnything: Bool {
        ssh.calls.contains { if case .runReading = $0 { true } else { false } }
    }

    /// Programs of the test's own, first on the `PATH`: a `getconf` that knows no
    /// Mac's folder, as Linux's, and a `date` that says one time always.
    private func asLinux(fixedDate: Bool = false) throws -> String {
        let bin = home.url.appending(path: "bin").path

        try FileManager.default.createDirectory(atPath: bin, withIntermediateDirectories: true)

        var tools = ["getconf": "#!/bin/sh\nexit 1\n"]

        if fixedDate {
            tools["date"] = "#!/bin/sh\necho 20261209-120000\n"
        }

        for (name, script) in tools {
            FileManager.default.createFile(atPath: bin + "/" + name, contents: Data(script.utf8), attributes: [.posixPermissions: 0o755])
        }

        return bin + ":/usr/bin:/bin"
    }

    @Test func thePictureIsKeptInAFolderOnlyTheAccountReadsAndItsPathPrinted() async throws {
        let path = try #require(try await stage(.png(Self.picture)).get().first)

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

        let path = try #require(try await stage(.file(path: file.path)).get().first)

        #expect(path.hasSuffix(".jpg"))
        #expect(FileManager.default.contents(atPath: path) == Self.picture)
    }

    @Test func severalImagesAreKeptInOrder() async throws {
        let paths = try await stage(.png(Self.picture), .png(Data("second".utf8))).get()

        #expect(paths.count == 2)
        #expect(paths.map { FileManager.default.contents(atPath: $0) } == [Self.picture, Data("second".utf8)])
    }

    @Test func aFolderThatOthersCouldReadIsMadeTheAccountsAlone() async throws {
        try FileManager.default.createDirectory(atPath: folder, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o755])

        _ = try await stage(.png(Self.picture)).get()

        #expect(try permissions(of: folder) == 0o700)
    }

    @Test func aFolderThatIsALinkIsRefusedAndNothingIsKept() async throws {
        let elsewhere = home.url.appending(path: "elsewhere").path

        try FileManager.default.createDirectory(atPath: elsewhere, withIntermediateDirectories: true)
        try FileManager.default.createSymbolicLink(atPath: ssh.temporary + "/hangar-images", withDestinationPath: elsewhere)

        let result = await stage(.png(Self.picture))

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

        _ = try await stage(.png(Self.picture)).get()

        #expect(!FileManager.default.fileExists(atPath: old))
        #expect(FileManager.default.fileExists(atPath: young))
        #expect(FileManager.default.fileExists(atPath: other))
    }

    // Where the folder is on a Linux machine: never in a shared `/tmp`.

    @Test func onLinuxWithoutTMPDIRTheRuntimeFolderOfTheAccountIsTaken() async throws {
        let runtime = home.url.appending(path: "run").path

        try FileManager.default.createDirectory(atPath: runtime, withIntermediateDirectories: true)
        ssh.stagingEnvironment = ["HOME": home.url.path, "PATH": try asLinux(), "XDG_RUNTIME_DIR": runtime]

        let path = try #require(try await stage(.png(Self.picture)).get().first)

        #expect(path.hasPrefix(canonical(runtime) + "/hangar-images/image-"))
    }

    @Test func onLinuxWithoutEitherTheCacheInTheHomeFolderIsTaken() async throws {
        ssh.stagingEnvironment = ["HOME": home.url.path, "PATH": try asLinux()]

        let path = try #require(try await stage(.png(Self.picture)).get().first)

        #expect(path.hasPrefix(canonical(home.url.path) + "/.cache/hangar/images/image-"))
        #expect(try permissions(of: canonical(home.url.path) + "/.cache/hangar/images") == 0o700)
    }

    @Test func aSharedOrRelativeTMPDIRIsPassedOver() async throws {
        for temporary in ["/tmp", "/usr", "relative/tmp"] {
            ssh.stagingEnvironment = ["HOME": home.url.path, "PATH": try asLinux(), "TMPDIR": temporary]

            let path = try #require(try await stage(.png(Self.picture)).get().first)

            #expect(path.hasPrefix(canonical(home.url.path) + "/.cache/hangar/images/"), "TMPDIR=\(temporary)")
        }
    }

    // A file that is there, and an upload that is cut short.

    private func runLine(bytes: Int, token: String, input: Data) async throws -> ProcessRun {
        try await ssh.run(commands.stageImage(extension: "png", bytes: bytes, token: token), input: input, timeout: .seconds(30))
    }

    @Test func aFileOfTheSameNameIsLeftAsItIs() async throws {
        ssh.stagingEnvironment = ["HOME": home.url.path, "PATH": try asLinux(fixedDate: true), "TMPDIR": ssh.temporary]

        let first = try await runLine(bytes: Self.picture.count, token: "same", input: Self.picture)
        let path = try SSHCommandLine.stagedPath(from: first).get()
        let second = try await runLine(bytes: 3, token: "same", input: Data("new".utf8))

        #expect(path == folder + "/image-20261209-120000-same.png")
        #expect(second.status == 75)
        #expect(FileManager.default.contents(atPath: path) == Self.picture)
    }

    @Test func anUploadCutShortLeavesNothing() async throws {
        let run = try await runLine(bytes: 1000, token: "cut", input: Data(count: 10))

        #expect(run.status == 74)
        #expect(String(decoding: run.errors, as: UTF8.self).contains("only 10 of 1000 bytes arrived"))
        #expect(try FileManager.default.contentsOfDirectory(atPath: folder).isEmpty)
    }

    // The limits.

    @Test func aPictureOverTheLimitIsNotSent() async {
        #expect(await stage(.png(Data(count: PastedImage.byteLimit + 1))) == .failure(.tooLarge))
        #expect(!sentAnything)
    }

    @Test func aPictureAtTheLimitIsSent() async throws {
        let path = try #require(try await stage(.png(Data(count: PastedImage.byteLimit))).get().first)

        #expect(try FileManager.default.attributesOfItem(atPath: path)[.size] as? Int == PastedImage.byteLimit)
    }

    @Test func aFileOverTheLimitIsNotSent() async throws {
        let file = home.url.appending(path: "huge.png")

        FileManager.default.createFile(atPath: file.path, contents: nil)

        let handle = try FileHandle(forWritingTo: file)

        try handle.truncate(atOffset: UInt64(PastedImage.byteLimit + 1))
        try handle.close()

        #expect(await stage(.file(path: file.path)) == .failure(.tooLarge))
        #expect(!sentAnything)
    }

    @Test func aDeviceIsReadNoFurtherThanTheLimit() async {
        #expect(await stage(.file(path: "/dev/zero")) == .failure(.tooLarge))
        #expect(!sentAnything)
    }

    @Test func moreImagesThanAPasteTakesAreNotSent() async {
        let many = [PastedImage](repeating: .png(Self.picture), count: PastedImage.countLimit + 1)

        #expect(await stage(all: many) == .failure(.tooMany))
        #expect(!sentAnything)
    }

    @Test func imagesOverTheLimitTogetherAreNotSent() async {
        let large = PastedImage.png(Data(count: PastedImage.byteLimit))

        #expect(await stage(large, large, large, large, large) == .failure(.tooMany))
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

    @Test func aTIFFPictureIsKeptAsPNG() async throws {
        let tiff = try #require(NSBitmapImageRepSample.tiff)
        let path = try #require(try await stage(.tiff(tiff)).get().first)

        #expect(path.hasSuffix(".png"))
        #expect(FileManager.default.contents(atPath: path)?.prefix(4) == Data([0x89, 0x50, 0x4E, 0x47]))
    }

    // What the machine printed.

    @Test func whatTheMachineSaidLastIsTheReasonItFailed() {
        let run = ProcessRun(status: 74, output: Data(), errors: Data("sh: 1: cannot create\nno space left on device\n".utf8))

        #expect(SSHCommandLine.stagedPath(from: run) == .failure(.failed(reason: "no space left on device")))
    }

    @Test func theLastLineIsThePathAfterAWelcome() {
        let run = ProcessRun(status: 0, output: Data("Welcome!\n/home/me/.cache/hangar/images/image-1.png\n".utf8), errors: Data())

        #expect(SSHCommandLine.stagedPath(from: run) == .success("/home/me/.cache/hangar/images/image-1.png"))
    }

    @Test func aLastLineThatIsNoPathOrHasControlCharactersFails() {
        for printed in ["Welcome!\n", "/home/me/image\u{1B}[2J.png\n", ""] {
            let run = ProcessRun(status: 0, output: Data(printed.utf8), errors: Data())

            #expect(SSHCommandLine.stagedPath(from: run) == .failure(.failed(reason: "the machine did not say where it kept the image")))
        }
    }
}

/// What a paste of several images leaves on the machine when one is not kept, with
/// `ssh` a fake: the ones kept before it are removed, by a command nobody waits for.
@MainActor
struct ImageStagingRollbackTests {
    @Test func whenOneIsNotKeptThoseKeptBeforeItAreRemoved() async throws {
        let folder = try TemporaryFolder()
        let machine = RemoteMachine.sample(name: "Playground")
        let commands = SSHCommandLine(controlPath: SSHControlPath(folder: folder.url.path + "/hangar-ssh", name: "0123456789abcdef"), destination: machine.destination)
        let ssh = FakeSSH()
        var kept = 0

        ssh.answer = { arguments in
            guard arguments.last?.hasPrefix("sh -c ") == true else {
                return ProcessRun(status: 0, output: Data(), errors: Data())
            }

            kept += 1

            return kept < 3
                ? ProcessRun(status: 0, output: Data("/run/user/1000/hangar-images/image-\(kept).png\n".utf8), errors: Data())
                : ProcessRun(status: 74, output: Data(), errors: Data("only 2 of 9 bytes arrived\n".utf8))
        }

        let connections = SSHConnections(ssh: ssh) { _ in commands }
        let images = [PastedImage](repeating: .png(Data("abc".utf8)), count: 3)

        await #expect(throws: ImageStagingError.failed(reason: "only 2 of 9 bytes arrived")) {
            try await connections.stage(images, on: machine)
        }

        #expect(ssh.spawns == [commands.removeImages(["/run/user/1000/hangar-images/image-1.png", "/run/user/1000/hangar-images/image-2.png"])])
    }
}
