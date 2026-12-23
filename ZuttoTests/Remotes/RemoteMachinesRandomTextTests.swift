//
//  RemoteMachinesRandomTextTests.swift
//  ZuttoTests
//

import Foundation
import Testing
@testable import Zutto

/// Random changes in random files, set and filled in every way a person may have: each
/// reads as the change says, and leaves every byte that is not what it is about.
struct RemoteMachinesRandomTextTests {
    private static let names = ["a", "b b", "Caf\\u00e9", "say \\\"x\\\"", "🧑‍💻", "e,{[", "f]}"]

    /// A file: what is before the entries, the entries, what is between them, and what is
    /// after them.
    private struct File {
        let head: String
        let entries: [String]
        let gaps: [String]
        let tail: String

        var text: String {
            head + zip(entries, gaps + [""]).map { $0 + $1 }.joined() + tail
        }
    }

    private static func file(_ random: inout Seeded) -> File {
        let line = pick("", "\n", "\r\n", &random)
        let indent = pick("", "  ", "\t", &random)
        let colon = pick(":", ": ", " : ", &random)
        let unknown = [#""x"\#(colon)1"#, #""tags"\#(colon)["}", {"name": "]"}]"#, #""n"\#(colon)-1.50E+2"#]

        var entries = names.shuffled(using: &random).prefix(Int.random(in: 0...5, using: &random)).map { name in
            var fields = [#""name"\#(colon)"\#(name)""#, #""destination"\#(colon)"host-\#(name.utf8.count)""#]

            if Bool.random(using: &random) {
                fields.append(#""enabled"\#(colon)\#(Bool.random(using: &random))"#)
            }

            if Bool.random(using: &random) {
                fields.append(#""kind"\#(colon)"\#(pick("mac", "linux", "mac", &random))""#)
            }

            fields += unknown.filter { _ in Int.random(in: 0..<4, using: &random) == 0 }
            fields.shuffle(using: &random)

            let blank = Bool.random(using: &random) ? line + indent + indent : " "

            return "{" + fields.map { blank + $0 }.joined(separator: ",") + blank + "}"
        }

        for bad in ["7", "{}", #"{"name": "bad"}"#, #"{"name":"dash","destination":"-o"}"#, "[]", "null"] where Int.random(in: 0..<6, using: &random) == 0 {
            entries.insert(bad, at: Int.random(in: 0...entries.count, using: &random))
        }

        let gaps = entries.dropLast().map { _ in pick("", " ", "  ", &random) + "," + line + indent }
        let before = Bool.random(using: &random) ? #""other"\#(colon){"machines": [1]}, "# : ""
        let after = Bool.random(using: &random) ? #","last"\#(colon)"\\""# : ""

        return File(
            head: "{\(line)\(before)\"machines\"\(colon)[\(line)\(indent)",
            entries: entries,
            gaps: gaps,
            tail: "\(line)]\(after)\(line)}\(line)"
        )
    }

    private static func pick(_ first: String, _ second: String, _ third: String, _ random: inout Seeded) -> String {
        [first, second, third][Int.random(in: 0..<3, using: &random)]
    }

    private static func change(_ machines: [RemoteMachine], _ random: inout Seeded) -> RemotesEdit {
        guard let machine = machines.randomElement(using: &random), let other = machines.randomElement(using: &random), Int.random(in: 0..<6, using: &random) > 0 else {
            return .add(.sample(name: "new \"one\"", isEnabled: Bool.random(using: &random), kind: .mac))
        }

        switch Int.random(in: 0..<4, using: &random) {
        case 0:
            return .remove(machine.id)

        case 1:
            return .move(machine.id, .before(other.id))

        case 2:
            return .move(machine.id, .after(other.id))

        default:
            return .change(machine.id, MachineChange(
                name: Bool.random(using: &random) ? "re\\named" : nil,
                destination: Bool.random(using: &random) ? RemoteMachine.sample(destination: "me@there").destination : nil,
                kind: Bool.random(using: &random) ? .mac : nil,
                isEnabled: Bool.random(using: &random) ? Bool.random(using: &random) : nil
            ))
        }
    }

    /// The entries of the file after the change, as they are to be: `nil` for the one that
    /// is new or changed.
    private static func entries(of file: File, after edit: RemotesEdit, places: [String: Int]) throws -> [String?] {
        func place(_ id: RemoteMachine.ID) throws -> Int {
            try #require(places[id])
        }

        var entries: [String?] = file.entries

        switch edit {
        case .add:
            entries.append(nil)

        case .change(let id, _):
            entries[try place(id)] = nil

        case .remove(let id):
            entries.remove(at: try place(id))

        case .move(let id, let to):
            let moved = entries.remove(at: try place(id))
            let other = try #require(entries.firstIndex(of: file.entries[try place(to.other)]))

            entries.insert(moved, at: to == .after(to.other) ? other + 1 : other)
        }

        return entries
    }

    @Test(arguments: 0..<40)
    func changeReadsAsItSaysAndLeavesTheRest(seed: Int) throws {
        var random = Seeded(state: UInt64(seed))

        for _ in 0..<60 {
            let file = Self.file(&random)
            let before = try RemoteMachineList.read(json: Data(file.text.utf8))
            let places = Dictionary(uniqueKeysWithValues: zip(before.list.machines.map(\.id), before.places))
            let edit = Self.change(before.list.machines, &random)
            let machines = try edit.machines(from: before.list.machines)
            let context = Comment(rawValue: "\(edit)\n\(file.text)")

            guard let data = try RemoteMachinesText.edited(Data(file.text.utf8), by: edit) else {
                #expect(machines == before.list.machines, context)

                continue
            }

            #expect(try RemoteMachineList(json: data).machines == machines, context)

            // What is around the list is there to the byte, and every entry in its place.
            let text = String(decoding: data, as: UTF8.self)
            let entries = try Self.entries(of: file, after: edit, places: places)
            let bracket = try #require(file.head.lastIndex(of: "["))
            let closing = try #require(file.tail.firstIndex(of: "]"))
            var rest = Substring(text)

            #expect(text.hasPrefix(file.head[...bracket]), context)
            #expect(text.hasSuffix(file.tail[closing...]), context)

            for entry in entries.compactMap(\.self) {
                let found = try #require(rest.range(of: entry), context)

                rest = rest[found.upperBound...]
            }

            // Only the entries change places: what is between them stays.
            if case .move = edit {
                let expected = file.head + zip(entries, file.gaps + [""]).map { ($0 ?? "") + $1 }.joined() + file.tail

                #expect(text == expected, context)
            }

            // Made once more it changes nothing, or cannot be made any more.
            let again = try? RemoteMachinesText.edited(data, by: edit)

            #expect(again == nil, context)
        }
    }
}
