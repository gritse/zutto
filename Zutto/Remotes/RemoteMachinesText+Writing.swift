//
//  RemoteMachinesText+Writing.swift
//  Zutto
//

import Foundation

// What Zutto writes into `remotes.json` by itself, set as the README sets it.

nonisolated extension RemoteMachinesText {
    /// What each field Zutto knows says of a machine, as JSON, in the order a new entry has
    /// them.
    static func values(of machine: RemoteMachine) -> [(field: RemoteMachinesField, value: String)] {
        [
            (.name, string(machine.name)),
            (.destination, string(machine.destination.text)),
            (.kind, string(machine.kind.rawValue)),
            (.enabled, machine.isEnabled ? "true" : "false"),
        ]
    }

    /// A new entry. A machine that is in use does not say so.
    ///
    /// - Parameters:
    ///   - before: The blanks before each field.
    ///   - colon: What stands between a key and its value.
    ///   - after: The blanks before the closing bracket.
    static func entry(for machine: RemoteMachine, before: String = " ", colon: String = ": ", after: String = " ") -> String {
        let said = values(of: machine).filter { $0.field != .enabled || !machine.isEnabled }
        let fields = said.map { "\(before)\(key($0.field))\(colon)\($0.value)" }

        return "{" + fields.joined(separator: ",") + after + "}"
    }

    /// A list of one machine, as the value of `machines` at the top of the file.
    static func list(of machine: RemoteMachine, lineBreak: String) -> [UInt8] {
        Array("[\(lineBreak)    \(entry(for: machine))\(lineBreak)  ]".utf8)
    }

    /// `machines` with a list of one machine.
    static func listField(of machine: RemoteMachine, lineBreak: String) -> [UInt8] {
        Array("\(key(.machines)): ".utf8) + list(of: machine, lineBreak: lineBreak)
    }

    /// A file of one machine.
    static func wholeFile(with machine: RemoteMachine) -> [UInt8] {
        Array("{\n  ".utf8) + listField(of: machine, lineBreak: "\n") + Array("\n}\n".utf8)
    }

    /// A field's name as it is written.
    static func key(_ field: RemoteMachinesField) -> String {
        "\"\(field.stringValue)\""
    }

    /// A text as a JSON string. Only what has to be escaped is.
    static func string(_ text: String) -> String {
        var string = ""

        for scalar in text.unicodeScalars {
            switch scalar {
            case "\"": string += "\\\""
            case "\\": string += "\\\\"
            case "\0"..."\u{1F}": string += String(format: "\\u%04x", scalar.value)
            default: string.unicodeScalars.append(scalar)
            }
        }

        return "\"\(string)\""
    }
}
