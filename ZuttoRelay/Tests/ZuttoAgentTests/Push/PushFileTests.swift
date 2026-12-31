//
//  PushFileTests.swift
//  ZuttoAgentTests
//

import Foundation
import Testing
@testable import ZuttoAgent
@testable import ZuttoAgentTestSupport
@testable import ZuttoRelay
@testable import ZuttoRelayTestSupport

/// The phones in their file: what is written is read the same, and a file this agent does not
/// understand is told from one that is broken.
struct PushFileTests {
    private let folder: TemporaryFolder
    private let file: PushFile

    init() throws {
        folder = try TemporaryFolder()
        file = PushFile(file: CatalogFile(place: CatalogPlace(folder: folder.url.path)))
    }

    private func put(_ text: String) throws {
        try Data(text.utf8).write(to: URL(fileURLWithPath: file.file.place.push))
    }

    @Test func whatIsWrittenIsReadTheSame() throws {
        let one = PushPhoneBench()
        let other = PushPhoneBench()
        let wishes = [
            PushWish(phone: one.id, states: ["blocked", "later"], rules: .waiting(60), since: ["blocked": 5, "later": 7], told: ["s": ["": ["blocked": 9]]], missingSince: 11, asked: 12),
            PushWish(phone: other.id, states: [], rules: nil, since: [:]),
        ]
        let phones = try [PushPhone(one.push()), PushPhone(other.push())]

        #expect(file.write(Array(zip(phones, wishes))) == nil)

        guard case .phones(let read) = file.read() else {
            Issue.record("the file is not read")

            return
        }

        #expect(read.map(\.0) == phones)
        #expect(read.map(\.1) == wishes)
    }

    /// The rules are in the words the phone said them in, also those that this agent does not
    /// know: a later one finds them there.
    @Test func rulesAreKeptAsTheyWereSaid() throws {
        let bench = PushPhoneBench()
        var rules = CatalogPushRules(settle: 99_999, states: ["done": CatalogPushRules.State(wait: 5, whileActive: ["mac": .drop])])

        rules.states?["done"]?.whileActive?["mac"] = "whisper"
        #expect(file.write([(try PushPhone(bench.push()), PushWish(phone: bench.id, states: ["done"], rules: rules, at: 1))]) == nil)

        let text = try String(contentsOfFile: file.file.place.push, encoding: .utf8)

        #expect(text.contains(#""rules":{"settle":99999,"states":{"done":{"wait":5,"while":{"mac":"whisper"}}}}"#))

        guard case .phones(let read) = file.read() else {
            Issue.record("the file is not read")

            return
        }

        #expect(read.first?.1.sent == rules)
        #expect(read.first?.1.rules == PushRules(rules))
    }

    /// What an agent from before the rules wrote: its one wait is not taken for them.
    @Test func phoneWithoutRulesGoesByTheUsualOnes() throws {
        let bench = PushPhoneBench()

        #expect(file.write([(try PushPhone(bench.push()), PushWish(phone: bench.id, states: ["done"], rules: nil, at: 1))]) == nil)

        let text = try String(contentsOfFile: file.file.place.push, encoding: .utf8)

        #expect(!text.contains("rules"))
        try put(text.replacingOccurrences(of: #""endpoint""#, with: #""delay":60,"endpoint""#))

        guard case .phones(let read) = file.read() else {
            Issue.record("the file is not read")

            return
        }

        #expect(read.first?.1.sent == nil)
        #expect(read.first?.1.rules == PushRules())
    }

    /// Who has an address can send the phone something, and who has the secret can write it.
    @Test func fileIsForThePersonAlone() throws {
        let bench = PushPhoneBench()

        #expect(file.write([(try PushPhone(bench.push()), PushWish(phone: bench.id, states: [], rules: nil, at: 1))]) == nil)

        let mode = try FileManager.default.attributesOfItem(atPath: file.file.place.push)[.posixPermissions] as? NSNumber

        #expect(mode?.intValue == 0o600)
    }

    @Test func noFileIsNoPhones() {
        guard case .phones(let read) = file.read() else {
            Issue.record("no file is not no phones")

            return
        }

        #expect(read.isEmpty)
    }

    @Test func laterFormatIsToldFromABrokenFile() throws {
        try put(#"{"format":2,"phones":"told another way"}"#)

        guard case .later(2) = file.read() else {
            Issue.record("a later format is not known as one")

            return
        }

        for broken in ["", "{", #"{"phones":[]}"#, #"{"format":1,"phones":7}"#] {
            try put(broken)

            guard case .unreadable = file.read() else {
                Issue.record("\(broken) is read")

                continue
            }
        }
    }

    /// What cannot be opened is not known, and not taken for nothing: only a file that is not
    /// there is.
    @Test func whatCannotBeOpenedIsNotNoPhones() throws {
        try FileManager.default.createDirectory(atPath: file.file.place.push, withIntermediateDirectories: false)

        guard case .closed = file.read() else {
            Issue.record("a folder in the file's place is read")

            return
        }

        try FileManager.default.removeItem(atPath: file.file.place.push)
        try FileManager.default.createSymbolicLink(atPath: file.file.place.push, withDestinationPath: "push.json")

        guard case .closed(ELOOP) = file.read() else {
            Issue.record("a link to itself is read")

            return
        }
    }

    /// One phone nobody could be told by leaves the others as they are.
    @Test func phoneThatCannotBeTakenIsLeftOut() throws {
        let bench = PushPhoneBench()
        var good = String(decoding: DaemonLine.encoded(bench.push()), as: UTF8.self)

        good = good.trimmingCharacters(in: .newlines)
        try put(#"{"format":1,"phones":[{"phone":"none"},\#(good),\#(good)]}"#)

        guard case .phones(let read) = file.read() else {
            Issue.record("the file is not read")

            return
        }

        #expect(read.map(\.0.id) == [bench.id])
    }
}
