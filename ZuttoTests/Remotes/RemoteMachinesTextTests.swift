//
//  RemoteMachinesTextTests.swift
//  ZuttoTests
//

import Foundation
import Testing
@testable import Zutto

/// One change in the bytes of `remotes.json`: what the file is afterwards, to the byte,
/// and which files are refused.
struct RemoteMachinesTextTests {
    typealias Change = MachineChange

    /// As the README has it.
    static let readme = """
        {
          "machines": [
            { "name": "Studio Mac", "destination": "studio", "kind": "mac" },
            { "name": "build-server", "destination": "me@build.example.com", "kind": "linux" }
          ]
        }

        """

    static let off = Change(isEnabled: false)
    static let on = Change(isEnabled: true)
    static let new = RemoteMachine.sample(name: "new", destination: "n")
    static let newLine = #"{ "name": "new", "destination": "n", "kind": "linux" }"#

    /// The file after the change, or `nil` when it stays as it is.
    private func edited(_ text: String?, _ edit: RemotesEdit) throws -> String? {
        try RemoteMachinesText.edited(text.map { Data($0.utf8) }, by: edit).map { String(decoding: $0, as: UTF8.self) }
    }

    /// Expects the change to replace one text in the file and leave the rest.
    private func expect(_ edit: RemotesEdit, in file: String, toReplace old: String, by new: String, sourceLocation: SourceLocation = #_sourceLocation) throws {
        try #require(file.components(separatedBy: old).count == 2, sourceLocation: sourceLocation)
        #expect(try edited(file, edit) == file.replacing(old, with: new), sourceLocation: sourceLocation)
    }

    private func expectRefused(_ file: String, _ edit: RemotesEdit, because reason: String? = nil, sourceLocation: SourceLocation = #_sourceLocation) {
        #expect(sourceLocation: sourceLocation) {
            try edited(file, edit)
        } throws: { error in
            guard case RemoteMachinesError.unwritable(let said) = error else {
                return false
            }

            return reason.map { said.contains($0) } ?? (error as? RemoteMachinesError == .cannotEdit)
        }
    }

    // MARK: A field

    @Test func switchingOffAddsTheFieldAfterTheLast() throws {
        try expect(.change("Studio Mac", Self.off), in: Self.readme, toReplace: #""kind": "mac" }"#, by: #""kind": "mac", "enabled": false }"#)
    }

    @Test(arguments: [
        (#"{"machines":[{"name":"a","destination":"b","enabled":false}]}"#, off),
        (#"{"machines":[{"name":"a","destination":"b"}]}"#, on),
        (#"{"machines":[{"name":"a","destination":"b"}]}"#, Change(kind: .linux)),
        (#"{"machines":[{"name":" a ","destination":" b "}]}"#, Change(name: "a", destination: RemoteMachine.sample(destination: "b").destination)),
    ])
    func changeThatChangesNothingWritesNothing(file: String, change: Change) throws {
        #expect(try edited(file, .change("a", change)) == nil)
    }

    @Test func valueIsReplacedWhereItStands() throws {
        let file = #"{"machines":[{"enabled":false,"name":"a","destination" : "b","kind":"mac","x":1}]}"#

        try expect(.change("a", Self.on), in: file, toReplace: "false", by: "true")
        try expect(.change("a", Change(destination: RemoteMachine.sample(destination: "c").destination)), in: file, toReplace: #""b""#, by: #""c""#)
        try expect(.change("a", Change(kind: .linux)), in: file, toReplace: #""mac""#, by: #""linux""#)
        try expect(.change("a", Change(name: "z")), in: file, toReplace: #""a""#, by: #""z""#)
    }

    @Test func severalFieldsAreChangedAtOnceAndAddedInTheirOrder() throws {
        let change = Change(name: "z", destination: RemoteMachine.sample(destination: "c").destination, kind: .mac, isEnabled: false)

        #expect(try edited(#"{"machines":[{"name":"a","destination":"b"}]}"#, .change("a", change))
            == #"{"machines":[{"name":"z","destination":"c","kind":"mac","enabled":false}]}"#)
    }

    @Test func addedFieldIsSetAsTheLastOne() throws {
        let file = "{\r\n\t\"machines\": [\r\n\t\t{\r\n\t\t\t\"name\" : \"a\",\r\n\t\t\t\"destination\" : \"b\"\r\n\t\t}\r\n\t]\r\n}"

        try expect(.change("a", Self.off), in: file, toReplace: "\"b\"", by: "\"b\",\r\n\t\t\t\"enabled\" : false")
    }

    @Test func nameIsWrittenAsJSON() throws {
        let file = #"{"machines":[{"name":"a","destination":"b"}]}"#

        try expect(.change("a", Change(name: #"say "hi" \o/ 🧑‍💻 é"#)), in: file, toReplace: #""a""#, by: #""say \"hi\" \\o/ 🧑‍💻 é""#)
        #expect(RemoteMachinesText.string("a\nb\u{1}/") == #""a\u000ab\u0001/""#)
    }

    @Test func nameSpelledWithEscapesStaysSo() throws {
        let file = #"{"machines":[{"name":"Caf\u00e9","destination":"b"}]}"#

        try expect(.change("Café", Change(destination: RemoteMachine.sample(destination: "c").destination)), in: file, toReplace: #""b""#, by: #""c""#)
    }

    // MARK: Adding

    @Test func machineIsAddedAfterTheLastSetAsItIs() throws {
        let last = #""kind": "linux" }"#

        try expect(.add(Self.new), in: Self.readme, toReplace: last, by: last + ",\n    " + Self.newLine)
        try expect(.add(.sample(name: "new", destination: "n", isEnabled: false)), in: Self.readme, toReplace: last, by: last + ",\n    " + #"{ "name": "new", "destination": "n", "kind": "linux", "enabled": false }"#)
        try expect(.add(Self.new), in: #"{"machines":[{"name":"a","destination":"b"}]}"#, toReplace: "}]", by: "}," + Self.newLine + "]")
    }

    @Test func machineIsSpreadOverLinesAsTheLastIs() throws {
        let file = "{\r\n\t\"machines\": [\r\n\t\t{\r\n\t\t\t\"name\" : \"a\",\r\n\t\t\t\"destination\" : \"b\"\r\n\t\t}\r\n\t]\r\n}"
        let added = "{\r\n\t\t\t\"name\" : \"new\",\r\n\t\t\t\"destination\" : \"n\",\r\n\t\t\t\"kind\" : \"linux\"\r\n\t\t}"

        try expect(.add(Self.new), in: file, toReplace: "\t\t}", by: "\t\t},\r\n\t\t" + added)
    }

    @Test func emptyListGetsTheMachineOnALineOfItsOwn() throws {
        try expect(.add(Self.new), in: #"{ "machines": [ ], "x": 1 }"#, toReplace: "[ ]", by: "[\n    \(Self.newLine)\n  ]")
        try expect(.add(Self.new), in: "{\n  \"note\": 1\n}\n", toReplace: "1", by: "1,\n  \"machines\": [\n    \(Self.newLine)\n  ]")
    }

    @Test(arguments: ["", " \n", "{}", " { }\n"])
    func fileThatSaysNothingIsWrittenWhole(file: String) throws {
        let whole = "{\n  \"machines\": [\n    \(Self.newLine)\n  ]\n}\n"

        #expect(try edited(file, .add(Self.new)) == whole)
        #expect(try edited(nil, .add(Self.new)) == whole)
        #expect(try RemoteMachinesText.edited(Data([0xEF, 0xBB, 0xBF]) + Data(file.utf8), by: .add(Self.new)) == Data([0xEF, 0xBB, 0xBF]) + Data(whole.utf8))
    }

    @Test func byteOrderMarkStays() throws {
        let mark = Data([0xEF, 0xBB, 0xBF])
        let edited = try RemoteMachinesText.edited(mark + Data(Self.readme.utf8), by: .change("Studio Mac", Change(kind: .linux)))

        #expect(edited == mark + Data(Self.readme.replacing(#""mac""#, with: #""linux""#).utf8))
    }

    // MARK: Removing and moving

    private static let three = #"{"machines": [ {"name":"a","destination":"1"} , {"name":"b","destination":"2"},  {"name":"c","destination":"3"} ]}"#
    private static let a = #"{"name":"a","destination":"1"}"#
    private static let b = #"{"name":"b","destination":"2"}"#
    private static let c = #"{"name":"c","destination":"3"}"#

    @Test func entryGoesWithOneComma() throws {
        try expect(.remove("a"), in: Self.three, toReplace: Self.a + " , ", by: "")
        try expect(.remove("b"), in: Self.three, toReplace: Self.b + ",  ", by: "")
        try expect(.remove("c"), in: Self.three, toReplace: ",  " + Self.c, by: "")
        #expect(try edited("{\"machines\": [\n  \(Self.a)\n]}", .remove("a")) == "{\"machines\": []}")
    }

    @Test(arguments: [
        (RemotesEdit.move("a", before: "c"), [b, a, c]),
        (.move("a", before: nil), [b, c, a]),
        (.move("c", before: "a"), [c, a, b]),
        (.move("c", before: "b"), [a, c, b]),
        (.move("b", before: "a"), [b, a, c]),
        (.move("b", before: nil), [a, c, b]),
    ])
    func entriesChangePlacesAndNothingElseMoves(edit: RemotesEdit, order: [String]) throws {
        #expect(try edited(Self.three, edit) == "{\"machines\": [ \(order[0]) , \(order[1]),  \(order[2]) ]}")
    }

    @Test(arguments: [RemotesEdit.move("a", before: "b"), .move("b", before: "c"), .move("c", before: nil), .move("a", before: "a"), .move("b", before: "b"), .move("c", before: "c")])
    func moveToThePlaceItHasWritesNothing(edit: RemotesEdit) throws {
        #expect(try edited(Self.three, edit) == nil)
    }

    /// An entry that is no machine is passed, and never lost.
    @Test func entryWithAProblemKeepsItsNeighbours() throws {
        let file = #"{"machines":[{"name":"a","destination":"1"},{"name":"bad"},7,{"name":"b","destination":"2"}]}"#

        #expect(try edited(file, .move("a", before: nil)) == #"{"machines":[{"name":"bad"},7,{"name":"b","destination":"2"},{"name":"a","destination":"1"}]}"#)
        #expect(try edited(file, .move("b", before: "a")) == #"{"machines":[{"name":"b","destination":"2"},{"name":"a","destination":"1"},{"name":"bad"},7]}"#)
        #expect(try edited(file, .move("a", before: "b")) == nil)
        #expect(try edited(file, .remove("b")) == #"{"machines":[{"name":"a","destination":"1"},{"name":"bad"},7]}"#)
        #expect(try edited(file, .change("b", Self.off)) == file.replacing(#""2"}"#, with: #""2","enabled":false}"#))
    }

    // MARK: What Zutto does not know

    @Test func whatZuttoDoesNotKnowStaysToTheByte() throws {
        let odd = #"{ "port": 2.20e1, "name": "a", "tags": ["x", {"a": "}],\"{"}], "destination": "1" , "note":null}"#
        let file = "{ \"v\" : [1, {\"machines\": []}],\"machines\":[\(odd), \(Self.b)] , \"z\":\"]}\"}"

        try expect(.change("a", Self.off), in: file, toReplace: #""note":null}"#, by: #""note":null, "enabled":false}"#)
        try expect(.change("b", Self.off), in: file, toReplace: #""2"}"#, by: #""2","enabled":false}"#)
        try expect(.remove("b"), in: file, toReplace: ", " + Self.b, by: "")
        try expect(.move("b", before: "a"), in: file, toReplace: "\(odd), \(Self.b)", by: "\(Self.b), \(odd)")
        try expect(.add(Self.new), in: file, toReplace: Self.b, by: Self.b + ", " + Self.newLine)
    }

    // MARK: Refused

    @Test func machineThatIsGoneOrANameThatIsTakenIsRefused() {
        expectRefused(Self.three, .remove("z"), because: "no machine named “z” any more")
        expectRefused(Self.three, .move("a", before: "z"), because: "no machine named “z” any more")
        expectRefused("", .change("a", Self.off), because: "no machine named “a” any more")
        expectRefused(Self.three, .change("a", Change(name: "b")), because: "a machine named “b” already")
        expectRefused(Self.three, .add(.sample(name: "b")), because: "a machine named “b” already")
    }

    @Test(arguments: [
        #"{"machines":[{"name":"a","destination":"1"}],"machines":[{"name":"a","destination":"1"}]}"#,
        #"{"machines":[{"name":"a","destination":"1","enabled":true,"enabled":true}]}"#,
    ])
    func fieldThatIsThereTwiceIsRefused(file: String) {
        expectRefused(file, .change("a", Self.off), because: "twice")
    }

    @Test(arguments: [
        (#"{"machines":[{"name":"a","destination":"1","en\u0061bled":true}]}"#, "backslash"),
        (#"{"m\u0061chines":[{"name":"a","destination":"1"}]}"#, "backslash"),
        (#"{"machines":[{"name":"a","destination":"1"},]}"#, "comma after the last machine"),
        (#"{"machines":[{"name":"a","destination":"1", }]}"#, "comma after the last field of “a”."),
        (#"{"machines":[{"name":"a","destination":"1"}],}"#, "comma after the last field."),
    ])
    func fileThatCannotBeChangedForSureIsRefusedAndSaysWhy(file: String, reason: String) throws {
        #expect(try RemoteMachineList(json: Data(file.utf8)).machines.count == 1)

        expectRefused(file, .change("a", Self.off), because: reason)
    }

    /// The second would become the machine once the first is gone, renamed or behind it.
    @Test func machineOfWhichThereAreTwoIsOnlyChangedInItsPlace() throws {
        let file = #"{"machines":[{"name":"a","destination":"1"},{"name":"a","destination":"2","enabled":false}]}"#

        for edit in [RemotesEdit.change("a", Change(name: "z")), .remove("a")] {
            expectRefused(file, edit, because: "more than one machine named “a”")
        }

        let between = file.replacing("},{", with: "},\(Self.b),{")

        expectRefused(between, .move("a", before: nil), because: "more than one machine named “a”")
        #expect(try edited(file, .change("a", Self.off)) == file.replacing(#""1"}"#, with: #""1","enabled":false}"#))
    }

    /// Nothing gets round the look at what was written.
    @Test func nameThatWouldNotBeReadIsNotWrittenInANewFileEither() {
        for file in ["", "{}", "{\"x\":1}"] {
            expectRefused(file, .add(.sample(name: " a")))
        }
    }

    @Test(arguments: ["{\"machines\": [", "[]", "{\"machines\": {}}", "machines"])
    func fileThatDoesNotReadIsRefusedWithTheReadersReason(file: String) throws {
        let reason = #expect(throws: RemoteMachinesError.self) { try RemoteMachineList(json: Data(file.utf8)) }

        #expect(throws: try #require(reason)) {
            try edited(file, .add(Self.new))
        }
    }

    @Test func fileThatDoesNotReadSaysWhatToDo() {
        for reason in ["Unexpected end of file", "Unexpected end of file."] {
            #expect(RemoteMachinesError.unreadable(reason: reason).messageOfAChange
                == "remotes.json could not be read: Unexpected end of file. Put it right with a text editor, and the change can be made.")
        }

        #expect(RemoteMachinesError.cannotEdit.messageOfAChange == RemoteMachinesError.cannotEdit.message)
    }

    @Test(arguments: [String.Encoding.utf16, .utf16LittleEndian, .utf16BigEndian, .utf32])
    func otherEncodingIsRefused(encoding: String.Encoding) throws {
        let data = try #require(Self.three.data(using: encoding))

        #expect {
            try RemoteMachinesText.edited(data, by: .remove("a"))
        } throws: { error in
            (error as? RemoteMachinesError)?.messageOfAChange.contains("Save it as UTF-8") == true
        }
    }

    /// The first that reads as a machine is the one meant.
    @Test func machineIsTheEntryTheReaderTookForIt() throws {
        let file = #"{"machines":[{"name":"a","destination":"-x"},{"name":"a","destination":"1"}]}"#

        #expect(try edited(file, .change("a", Self.off)) == file.replacing(#""1"}"#, with: #""1","enabled":false}"#))
    }
}
