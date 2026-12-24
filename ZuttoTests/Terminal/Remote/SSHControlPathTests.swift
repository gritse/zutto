//
//  SSHControlPathTests.swift
//  ZuttoTests
//

import Foundation
import Testing
@testable import Zutto
@testable import ZuttoRelay
@testable import ZuttoRelayTestSupport

/// Where the socket of the shared connection to a machine is: a path of its own for
/// each machine as it is reached now, short enough for `ssh` to bind, in a folder for
/// the person alone.
struct SSHControlPathTests {
    private static let temporary = "/var/folders/x3/8ck3h6js681b24d0_tw_p5dc0000gn/T/"

    private func path(name: String = "Playground", destination: String = "playground", in folder: String = temporary) -> SSHControlPath {
        SSHControlPath(for: .sample(name: name, destination: destination), temporaryFolder: folder, user: 501)
    }

    @Test func socketIsNamedBySixteenDigitsInAFolderOfTheUsersTemporaryFolder() {
        let path = path()

        #expect(path.folder == Self.temporary + "zutto-ssh")
        #expect(path.name.count == 16)
        #expect(path.name.allSatisfy { $0.isHexDigit && !$0.isUppercase })
        #expect(path.path == path.folder + "/" + path.name)
        #expect(path.argument == path.path)
    }

    @Test func sameMachineIsTheSamePath() {
        #expect(path() == path())
        #expect(path(in: "/var/folders/x3/8ck3h6js681b24d0_tw_p5dc0000gn/T") == path())
    }

    /// ssh uses a connection it finds at the path whatever destination it is given:
    /// a machine whose destination changed must not find the connection to where
    /// it was before.
    @Test func machineWithAnotherDestinationHasAnotherPath() {
        #expect(path(destination: "playground").name != path(destination: "claude@192.168.34.6").name)
    }

    @Test func twoMachinesWithOneDestinationHaveTwoPaths() {
        #expect(path(name: "Playground").name != path(name: "Sandbox").name)
    }

    /// The name and the destination are told apart: what one ends with is not what
    /// the other starts with.
    @Test func nameAndDestinationAreNotRunTogether() {
        #expect(path(name: "ab", destination: "c").name != path(name: "a", destination: "bc").name)
    }

    /// A machine's name can be long and can hold what no file's name can.
    @Test func nameOfTheMachineDoesNotShowInThePath() {
        let path = path(name: "Build/box " + String(repeating: "x", count: 300))

        #expect(path.name.count == 16)
        #expect(path.path.utf8.count == (Self.temporary + "zutto-ssh/").utf8.count + 16)
    }

    /// While it sets a connection up, ssh binds a socket at the path with seventeen
    /// bytes added, and an address holds 103.
    @Test func pathInAMacsTemporaryFolderLeavesRoomForWhatSSHAdds() {
        #expect(path().path.utf8.count == 75)
        #expect(SSHControlPath.longestPath + 17 == 103)
        #expect(SSHControlPath(for: .sample()).path.utf8.count <= SSHControlPath.longestPath)
    }

    @Test func temporaryFolderThatIsTooDeepGivesAFolderInTmpNamedWithTheUser() {
        let deep = "/var/folders/x3/8ck3h6js681b24d0_tw_p5dc0000gn/T/a-deeper-folder/"

        #expect(path(in: deep).folder == "/tmp/zutto-ssh-501")
        #expect(path(in: deep).name == path().name)
        #expect(path(in: deep).path.utf8.count <= SSHControlPath.longestPath)
    }

    @Test func pathThatJustFitsStaysInTheTemporaryFolder() {
        let fitting = "/" + String(repeating: "t", count: SSHControlPath.longestPath - "/zutto-ssh/".utf8.count - 16 - 1) + "/"
        let tooLong = "/" + String(repeating: "t", count: SSHControlPath.longestPath - "/zutto-ssh/".utf8.count - 16) + "/"

        #expect(path(in: fitting).path.utf8.count == SSHControlPath.longestPath)
        #expect(path(in: fitting).folder == fitting + "zutto-ssh")
        #expect(path(in: tooLong).folder == "/tmp/zutto-ssh-501")
    }

    /// ssh reads a percent sign in the path as the start of something to fill in.
    @Test func percentSignInTheFolderIsDoubledForSSHAndNotInThePathItself() {
        let path = path(in: "/tmp/100%/")

        #expect(path.path.hasPrefix("/tmp/100%/zutto-ssh/"))
        #expect(path.argument.hasPrefix("/tmp/100%%/zutto-ssh/"))
    }

    /// Each percent sign is doubled, also one with a combining mark after it, which
    /// is another character to Swift.
    @Test func percentSignWithACombiningMarkAfterItIsDoubled() {
        let path = SSHControlPath(folder: "/tmp/100%\u{301}/zutto-ssh", name: "0123456789abcdef")

        #expect(path.argument.unicodeScalars.elementsEqual("/tmp/100%%\u{301}/zutto-ssh/0123456789abcdef".unicodeScalars))
    }

    // MARK: The folder

    @Test func folderIsMadeForThePersonAlone() throws {
        let above = try TemporaryFolder()
        let path = SSHControlPath(folder: above.url.path + "/zutto-ssh", name: "0123456789abcdef")

        #expect(path.prepareFolder())
        #expect(SocketByHand.mode(of: path.folder) == S_IFDIR | 0o700)
        #expect(path.prepareFolder())
    }

    /// Whoever can put a socket into the folder is who ssh would speak to. A folder
    /// that others can use is left as it is, and not used.
    @Test func folderThatOthersCanUseIsNotUsedAndNotChanged() throws {
        let above = try TemporaryFolder()
        let path = SSHControlPath(folder: above.url.path + "/zutto-ssh", name: "0123456789abcdef")

        try FileManager.default.createDirectory(atPath: path.folder, withIntermediateDirectories: false, attributes: [.posixPermissions: 0o755])

        #expect(!path.prepareFolder())
        #expect(SocketByHand.mode(of: path.folder) == S_IFDIR | 0o755)
    }

    @Test func fileOrALinkWhereTheFolderShouldBeIsNotUsed() throws {
        let above = try TemporaryFolder()
        let file = SSHControlPath(folder: above.url.path + "/file", name: "0123456789abcdef")
        let link = SSHControlPath(folder: above.url.path + "/link", name: "0123456789abcdef")

        #expect(FileManager.default.createFile(atPath: file.folder, contents: nil))
        try FileManager.default.createSymbolicLink(atPath: link.folder, withDestinationPath: above.url.path)

        #expect(!file.prepareFolder())
        #expect(!link.prepareFolder())
    }

    @Test func folderThatCannotBeMadeIsNotUsed() {
        #expect(!SSHControlPath(folder: "/nonexistent/zutto-ssh", name: "0123456789abcdef").prepareFolder())
    }
}
