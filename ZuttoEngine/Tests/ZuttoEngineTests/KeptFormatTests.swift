//
//  KeptFormatTests.swift
//  ZuttoEngineTests
//

import Foundation
import Testing
@testable import ZuttoEngine
@testable import ZuttoProtocol
import ZuttoPush
import ZuttoSSH

/// The formats of what is kept, against the golden files: what was written once is
/// read, and written again byte for byte.
struct KeptFormatTests {
    private func bytes(_ text: String) -> Data {
        Data(text.utf8)
    }

    @Test func theMachinesFileIsReadAndWrittenAsTheGoldenOne() throws {
        guard case .found(let file) = KeptFormat.reading(Golden.machines, as: MachinesFile.self) else {
            Issue.record("the golden file is not read")

            return
        }

        #expect(file.format == 1)
        #expect(file.records == Golden.records)
        #expect(try KeptFormat.bytes(of: MachinesFile(Golden.records)) == Golden.machines)
    }

    @Test func theKnownHostsFileIsReadAndWrittenAsTheGoldenOne() throws {
        guard case .found(let file) = KeptFormat.reading(Golden.knownHosts, as: KnownHostsFile.self) else {
            Issue.record("the golden file is not read")

            return
        }

        #expect(file.format == 1)
        #expect(file.known == Golden.hosts)
        #expect(try KeptFormat.bytes(of: KnownHostsFile(Golden.hosts)) == Golden.knownHosts)
    }

    @Test func whatWasNotFinishedIsReadAndWrittenAsTheGoldenOne() throws {
        guard case .found(let file) = KeptFormat.reading(Golden.unfinished, as: UnfinishedFile.self) else {
            Issue.record("the golden file is not read")

            return
        }

        let messages = file.messages(with: MessageFiles(folder: URL(filePath: "/nowhere")))
        let draft = try #require(file.draft)

        #expect(messages.map(\.text) == ["Zażółć\ngęślą 🐢", "run the tests", "look"])
        #expect(messages.map(\.state) == [.inDoubt, .inDoubt, .inDoubt])
        #expect(messages.map(\.tab.machine) == [Golden.records[0].id, Golden.records[0].id, Golden.records[1].id])

        #expect(file.catalogs == [messages[0].tab: "C0000000-0000-4000-8000-00000000000B"])

        // Its file is not there, as after it was sent: the word in the file is `written`.
        #expect(file.messages[0].state == "written")
        #expect(messages[0].files.isEmpty)
        #expect(file.messages[0].files.map(\.name) == ["a.png"])

        #expect(draft.host == "attic.example")
        #expect(draft.port == "2222")
        #expect(draft.user == "zoë")
        #expect(draft.system == .mac)

        #expect(try KeptFormat.bytes(of: file) == Golden.unfinished)
    }

    @Test func theKeyIsReadAndWrittenAsTheGoldenOne() async throws {
        guard case .found(let key) = KeptFormat.reading(Golden.phoneKey, as: KeptKey.self) else {
            Issue.record("the golden key is not read")

            return
        }

        let signer = try #require(await MemoryKeys().signer(of: key.kind, key: key.key))

        #expect(key.format == 1)
        #expect(key.kind == .software)
        #expect(key.public == Golden.keyLine)
        #expect(Golden.keyLine.hasPrefix(signer.publicKey + " "))
        #expect(try KeptFormat.bytes(of: key) == Golden.phoneKey)
    }

    @Test func aKeyOfTheSecureEnclaveIsWrittenWithItsKind() throws {
        let key = KeptKey(kind: .secureEnclave, key: Data([1, 2, 3]), public: "ecdsa-sha2-nistp256 AAAA Zutto on iPhone, 2026-12-24")
        let written = String(decoding: try KeptFormat.bytes(of: key), as: UTF8.self)

        #expect(written == #"{"format":1,"key":"AQID","kind":"secure-enclave","public":"ecdsa-sha2-nistp256 AAAA Zutto on iPhone, 2026-12-24"}"# + "\n")
        #expect(KeptFormat.reading(Data(written.utf8), as: KeptKey.self) == .found(key))
    }

    @Test func theInstallationsIdIsReadAndWrittenAsTheGoldenOne() throws {
        #expect(KeptFormat.reading(Golden.installation, as: KeptInstallation.self) == .found(KeptInstallation(id: Golden.installationID)))
        #expect(try KeptFormat.bytes(of: KeptInstallation(id: Golden.installationID)) == Golden.installation)
    }

    @Test func whoWantsToBeToldIsReadAndWrittenAsTheGoldenOne() throws {
        let file = PushFile(
            on: true,
            states: ["blocked", "error"],
            registered: PushFile.Registered(at: 1_798_570_000_000, body: "47DEQpj8HBSa-_TImW-5JCeuQeRkm5NMpJWZG3hSuFU", refreshAfter: 86_400)
        )

        #expect(KeptFormat.reading(Golden.push, as: PushFile.self) == .found(file))
        #expect(try KeptFormat.bytes(of: file) == Golden.push)
        #expect(try KeptFormat.bytes(of: PushFile()) == bytes(#"{"format":1,"on":false,"states":["blocked"]}"# + "\n"))

        // Rules are there only while somebody changed them, and a word that is not known stays.
        let ruled = bytes(#"{"format":1,"on":true,"rules":{"settle":20,"states":{"done":{"while":{"mac":"a later word"}}}},"states":["blocked"]}"# + "\n")

        #expect(try KeptFormat.reading(ruled, as: PushFile.self).found.map(KeptFormat.bytes) == ruled)
        #expect(KeptFormat.reading(ruled, as: PushFile.self).found?.rules?.settle == 20)

        // Nonsense there costs the rules alone, never the "on".
        #expect(KeptFormat.reading(bytes(#"{"format":1,"on":true,"rules":7,"states":["blocked"]}"#), as: PushFile.self).found?.on == true)
    }

    @Test func whatAppAndExtensionShareIsReadAndWrittenAsTheGoldenOne() throws {
        guard case .found(let shared) = KeptFormat.reading(Golden.shared, as: PushShared.self) else {
            Issue.record("the golden item is not read")

            return
        }

        let phone = try #require(UUID(uuidString: "2BC6B56C-B398-40EF-99D6-A42880978A87"))
        let machine = try #require(shared.machine(phone: phone))

        #expect(shared.device?.id.uuidString == "7C9E6679-7425-40DE-944B-E07FC1F90AE7")
        #expect(shared.leaving.map(\.id.uuidString) == ["1F0A6679-7425-40DE-944B-E07FC1F90AE7"])
        #expect(machine.machine == Golden.records[0].id.rawValue)
        #expect(machine.name == "Workshop")
        #expect(machine.keys != nil)

        // Worked out by another program.
        #expect(machine.reached == Golden.records[0].login.mark(for: phone))

        // The extension reads the same bytes by itself.
        #expect(PushShared(reading: Golden.shared) == shared)
        #expect(try KeptFormat.bytes(of: shared) == Golden.shared)
    }

    /// What an app wrote before there was a field, as the ones that can be missing now: it is
    /// read, or an update would throw the keys away.
    @Test func whatHasNotEveryFieldIsStillRead() {
        #expect(KeptFormat.reading(bytes(#"{"format":1,"on":true,"states":["blocked"]}"#), as: PushFile.self) == .found(PushFile(on: true)))
        #expect(KeptFormat.reading(bytes(#"{"format":1,"leaving":[],"machines":[]}"#), as: PushShared.self) == .found(PushShared()))

        // And what a newer app added is skipped.
        #expect(KeptFormat.reading(bytes(#"{"format":1,"later":{"a":1},"on":true,"states":["blocked"]}"#), as: PushFile.self) == .found(PushFile(on: true)))
    }

    /// One login, however it was typed, has one mark, and no other has it.
    @Test func howAMachineIsReachedIsComparedByItsMark() {
        let phone = UUID()
        let record = MachineRecord.sample(host: "Workshop.Example.", user: "zoë")
        let same = MachineRecord.sample(2, name: "Another name", host: "workshop.example", user: "zoe\u{308}")
        let others = [
            MachineRecord.sample(host: "workshop.example", port: 2222, user: "zoë"),
            .sample(host: "workshop.example", user: "root"),
            .sample(host: "attic.example", user: "zoë"),
            .sample(host: "workshop.example\",\"22", port: 22, user: "zoë"),
        ]

        #expect(record.isReachedAs(same))
        #expect(record.login.mark(for: phone) == same.login.mark(for: phone))
        #expect(record.login.mark(for: phone) != record.login.mark(for: UUID()))

        for other in others {
            #expect(!record.isReachedAs(other))
            #expect(record.login.mark(for: phone) != other.login.mark(for: phone))
        }
    }

    @Test func whatIsSharedHasTheNameTheExtensionKnows() {
        #expect(KeychainItem.push.rawValue == PushShared.account)
        #expect(SystemKeychain().service == PushShared.service)
        #expect(KeptFormat.current == PushShared.format)
    }

    @Test func anEmptyListIsWrittenWithItsFormat() throws {
        #expect(try KeptFormat.bytes(of: MachinesFile([])) == bytes(#"{"format":1,"machines":[]}"# + "\n"))
        #expect(try KeptFormat.bytes(of: KnownHostsFile([])) == bytes(#"{"format":1,"hosts":[]}"# + "\n"))
    }

    @Test func aFieldThatIsNotKnownIsSkipped() {
        let file = bytes(#"{"format":1,"later":{"a":1},"machines":[{"host":"h","id":"5B1D2C3E-4F5A-4B6C-8D7E-9F0A1B2C3D4E","kind":"mac","name":"n","port":22,"user":"u","colour":"red"}]}"#)

        guard case .found(let read) = KeptFormat.reading(file, as: MachinesFile.self) else {
            Issue.record("a file with a field more is not read")

            return
        }

        #expect(read.records?.map(\.name) == ["n"])
    }

    @Test(arguments: [
        #"{"format":2,"machines":[]}"#,
        #"{"format":2,"machines":"another shape"}"#,
        #"{"format":17}"#,
    ])
    func whatANewerAppWroteIsToldFromWhatIsBroken(text: String) {
        #expect(KeptFormat.reading(bytes(text), as: MachinesFile.self) == .unreadable(isFromANewerApp: true))
    }

    @Test(arguments: [
        "",
        "not JSON",
        "[]",
        "{}",
        #"{"machines":[]}"#,
        #"{"format":0,"machines":[]}"#,
        #"{"format":-1,"machines":[]}"#,
        #"{"format":"1","machines":[]}"#,
        #"{"format":1}"#,
        #"{"format":1,"machines":{}}"#,
        #"{"format":1,"machines":[{"id":"5B1D2C3E-4F5A-4B6C-8D7E-9F0A1B2C3D4E"}]}"#,
        #"{"format":1,"machines":[]"#,
    ])
    func whatIsBrokenIsNotRead(text: String) {
        #expect(KeptFormat.reading(bytes(text), as: MachinesFile.self) == .unreadable(isFromANewerApp: false))
    }

    @Test(arguments: [
        #"{"host":"h","id":"no id","kind":"linux","name":"n","port":22,"user":"u"}"#,
        #"{"host":"h","id":"5B1D2C3E-4F5A-4B6C-8D7E-9F0A1B2C3D4E","kind":"windows","name":"n","port":22,"user":"u"}"#,
        #"{"host":"h","id":"5B1D2C3E-4F5A-4B6C-8D7E-9F0A1B2C3D4E","kind":"linux","name":"n","port":0,"user":"u"}"#,
        #"{"host":"h","id":"5B1D2C3E-4F5A-4B6C-8D7E-9F0A1B2C3D4E","kind":"linux","name":"n","port":70000,"user":"u"}"#,
    ])
    func aMachineThisAppDoesNotWriteMakesItsFileUnread(entry: String) {
        let good = #"{"host":"h","id":"0E9D8C7B-6A5F-4E3D-9C2B-1A0F9E8D7C6B","kind":"linux","name":"n","port":22,"user":"u"}"#

        for entries in [entry, good + "," + entry] {
            guard case .found(let file) = KeptFormat.reading(bytes(#"{"format":1,"machines":["# + entries + "]}"), as: MachinesFile.self) else {
                Issue.record("the file is not read at all")

                return
            }

            #expect(file.records == nil)
        }
    }

    @Test func anIdThatIsThereTwiceMakesItsFileUnread() {
        let entry = #"{"host":"h","id":"5B1D2C3E-4F5A-4B6C-8D7E-9F0A1B2C3D4E","kind":"linux","name":"n","port":22,"user":"u"}"#

        guard case .found(let file) = KeptFormat.reading(bytes(#"{"format":1,"machines":["# + entry + "," + entry + "]}"), as: MachinesFile.self) else {
            Issue.record("the file is not read at all")

            return
        }

        #expect(file.records == nil)
    }

    @Test(arguments: [
        #"[{"host":"h","key":"no key","port":22}]"#,
        #"[{"host":"h","key":"ssh-rsa AAAAB3NzaC1yc2EAAAADAQABAAAAgQC7","port":22}]"#,
        #"[{"host":"h","key":"ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAILvsbI8wVdYlJ61B/r+UMP0QGzUz6A948qMiQ0NN7frv a comment","port":22}]"#,
        #"[{"host":"h","key":"ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAILvsbI8wVdYlJ61B/r+UMP0QGzUz6A948qMiQ0NN7frv","port":22},{"host":"H","key":"ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAILvsbI8wVdYlJ61B/r+UMP0QGzUz6A948qMiQ0NN7frv","port":22}]"#,
    ])
    func aHostKeyThisAppDoesNotWriteMakesItsFileUnread(hosts: String) {
        guard case .found(let file) = KeptFormat.reading(bytes(#"{"format":1,"hosts":"# + hosts + "}"), as: KnownHostsFile.self) else {
            Issue.record("the file is not read at all")

            return
        }

        #expect(file.known == nil)
    }
}
