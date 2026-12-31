//
//  PushRules+Text.swift
//  Zutto Agent
//

import ZuttoRelay

// What a phone's rules say otherwise than the usual ones, for the log: a sentence for each, with
// the numbers as they count here, within their limits.

nonisolated extension CatalogPushRules {
    /// What is not as in `usual`, in one order, and what is not known here.
    var unusual: [String] {
        let usual = CatalogPushRules.usual
        var said: [String] = []

        if let settle, settle != usual.settle {
            said.append("a message waits \(Self.within(Self.settleLimits, settle)) s after the last app that held it was left")
        }

        for (kind, app) in Self.sorted(apps) {
            let name = Self.app(kind)
            let usual = usual.apps?[kind]

            if let active = app.active, active != usual?.active {
                said.append("\(name) \(Self.use(active))")
            }

            if let silent = app.silent, silent != usual?.silent {
                said.append("\(name) counts as gone \(Self.within(Self.silentLimits, silent)) s after its last word")
            }

            if let gone = app.gone, gone != usual?.gone {
                said.append("\(name) counts as gone \(Self.within(Self.goneLimits, gone)) s after its connection ended")
            }
        }

        for (name, state) in Self.sorted(states) {
            guard let known = PushNeed.State(rawValue: name) else {
                said.append("it has a rule for \"\(Self.word(name))\", which is not known here")

                continue
            }

            said += state.unusual(usual.states?[name]).map { "for \"\(known.words)\": \($0)" }
        }

        return said
    }

    fileprivate static func sorted<Value>(_ values: [String: Value]?) -> [(key: String, value: Value)] {
        (values ?? [:]).sorted { $0.key < $1.key }
    }

    fileprivate static func within(_ limits: ClosedRange<Int>, _ seconds: Int) -> Int {
        min(max(seconds, limits.lowerBound), limits.upperBound)
    }

    fileprivate static func app(_ kind: String) -> String {
        switch kind {
        case CatalogClient.mac: "a Mac"
        case CatalogClient.iphone: "an iPhone"
        case CatalogClient.android: "an Android phone"
        default: "an app of the kind \"\(word(kind))\""
        }
    }

    fileprivate static func use(_ active: [App.Entry]) -> String {
        guard !active.isEmpty else {
            return "never counts as in use"
        }

        let line = String(decoding: DaemonLine.encoded(active), as: UTF8.self)

        return "counts as in use when it says one of \(line.filter { isHarmless($0) || "{}[]:,\"".contains($0) })"
    }

    /// A word of the phone's, of characters that belong in one.
    static func word(_ word: String) -> String {
        String(word.filter(isHarmless).prefix(32))
    }

    private static func isHarmless(_ character: Character) -> Bool {
        character.isASCII && (character.isLetter || character.isNumber || character == "_" || character == "-")
    }
}

nonisolated private extension CatalogPushRules.State {
    typealias Rules = CatalogPushRules

    func unusual(_ usual: CatalogPushRules.State?) -> [String] {
        var said: [String] = []

        if let wait, wait != usual?.wait {
            said.append("it has to last \(Rules.within(Rules.waitLimits, wait)) s")
        }

        if let longest, longest != usual?.longest {
            said.append("it is held for \(Rules.within(Rules.longestLimits, longest)) s at most")
        }

        for (kind, active) in Rules.sorted(active) where active != usual?.active?[kind] {
            said.append("\(Rules.app(kind)) \(Rules.use(active))")
        }

        for (kind, word) in Rules.sorted(whileActive) where word != usual?.whileActive?[kind] {
            said.append(Rules.Act(rawValue: word)?.words(Rules.app(kind)) ?? Self.unknown(word, kind))
        }

        for (kind, word) in Rules.sorted(seen) where word != usual?.seen?[kind] {
            said.append(Rules.Seen(rawValue: word)?.words(Rules.app(kind)) ?? Self.unknown(word, kind))
        }

        return said
    }

    private static func unknown(_ word: String, _ kind: String) -> String {
        "\"\(Rules.word(word))\" about \(Rules.app(kind)) is not known here, so that is as usual"
    }
}

nonisolated private extension CatalogPushRules.Act {
    func words(_ app: String) -> String {
        switch self {
        case .hold: "it is held while \(app) is in use"
        case .holdVisible: "it is held only while \(app) has the tab on its screen"
        case .send: "it is sent also while \(app) is in use"
        case .drop: "it is never told when \(app) was in use as it happened"
        }
    }
}

nonisolated private extension CatalogPushRules.Seen {
    func words(_ app: String) -> String {
        switch self {
        case .input: "it was seen once somebody used \(app)"
        case .visible: "it was seen once it was on the screen of \(app)"
        case .inputVisible: "it was seen once somebody used \(app) with the tab on its screen"
        case .never: "\(app) never shows that it was seen"
        }
    }
}
