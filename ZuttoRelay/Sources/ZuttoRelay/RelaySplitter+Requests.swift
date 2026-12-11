//
//  RelaySplitter+Requests.swift
//  Zutto
//

// Whether a string that is kept back, and whole, may be a question.

nonisolated extension RelaySplitter {
    /// Whether the string that is kept back, which is whole, may be a question: for a
    /// command, `?` is one of its parameters, and not in one, as in a link's query.
    ///
    /// A command that asks for one color and sets another, as `OSC 10 ; ? ; #0000ff`
    /// does, is no question: kept from the window, the window would never get the
    /// setting. It goes on with the rest, and the window answers it. The headless
    /// terminal takes the setting, and what it answers is dropped, as for any output
    /// (`RelayScreen`), which also makes the window owe that answer.
    var isRequest: Bool {
        let body = held[2...]

        guard held[1] == UInt8(ascii: "]") else {
            return body.starts(with: Self.settingRequest) || body.starts(with: Self.capabilityRequest)
        }

        let parameters = Array(body.dropLast(held.last == Self.bell ? 1 : 2).split(separator: UInt8(ascii: ";")))

        guard parameters.contains(where: Self.isQuestionMark) else {
            return false
        }

        return !Self.setsAColor(parameters)
    }

    private static func isQuestionMark(_ parameter: ArraySlice<UInt8>) -> Bool {
        parameter.elementsEqual([UInt8(ascii: "?")])
    }

    /// Whether a color command sets a color besides asking for one: `OSC 4`, whose
    /// parameters are pairs of a color's number and its value, or one of `OSC 10` to
    /// `OSC 19`, whose parameters are the values of the colors from its own on. A value
    /// that is not `?` sets that color.
    private static func setsAColor(_ parameters: [ArraySlice<UInt8>]) -> Bool {
        guard let first = parameters.first, let command = Int(String(decoding: first, as: UTF8.self)) else {
            return false
        }

        let values: [ArraySlice<UInt8>]

        switch command {
        case 4:
            values = stride(from: 2, to: parameters.count, by: 2).map { parameters[$0] }

        case 10...19:
            values = Array(parameters.dropFirst())

        default:
            return false
        }

        return values.contains { !isQuestionMark($0) }
    }

    /// How a `DCS` that asks for a setting starts: DECRQSS.
    static let settingRequest = Array("$q".utf8)

    /// How a `DCS` that asks for a terminfo capability starts: XTGETTCAP.
    static let capabilityRequest = Array("+q".utf8)
}
