//
//  PushNews+Text.swift
//  Zutto Agent
//

import ZuttoRelay

// The news as lines for a person who wants to know why the phone rang, or why it did not. There is
// no name in them and nothing that a program or an app wrote but words that are known: tabs,
// phones and apps are the first eight characters of their ids.

nonisolated extension PushNews {
    /// The lines: one, and for a phone's own rules one more for each thing that is not as usual, so
    /// that none is too long.
    ///
    /// - Parameter phoneCount: How many phones there are: whose rules an app counts by is said only
    ///   when it is not everybody's.
    func lines(phoneCount: Int) -> [String] {
        guard case .asked(let phone, _, let rules?, _) = what else {
            return [text(phoneCount: phoneCount)]
        }

        return [text(phoneCount: phoneCount)] + rules.unusual.map { "\(Self.phone(phone)) has a rule of its own: \($0)" }
    }

    private func text(phoneCount: Int) -> String {
        switch what {
        case .started:
            return "Zutto's agent started: no phone is told anything for half a minute, until it knows who is there"

        case .woke:
            return "this machine woke: no phone is told anything for half a minute, until it is known who is there"

        case .asked(let phone, let states, let rules, let areTooLong):
            let by = areTooLong ? "by the usual rules, as its own are too long"
                : rules?.unusual.isEmpty ?? true ? "by the usual rules"
                : "by the usual rules but for what follows"

            return "\(Self.phone(phone)) asks to be told \(Self.wishes(states)), \(by)"

        case .notAsked(let need, let phone):
            return "\(need.name) \(need.state.words), and \(Self.phone(phone)) does not ask to be told of that"

        case .forgotten(let phone):
            return "\(Self.phone(phone)) is told nothing any more"

        case .isThere(let who, let phones):
            return "\(who.name) \(who.isThere)\(Self.whose(phones, of: phoneCount))"

        case .isNotThere(let who, let left, let phones):
            return "\(who.name) \(who.isNotThere(left))\(Self.whose(phones, of: phoneCount))"

        case .began(let need):
            return "\(need.name) \(need.state.words)"

        case .over(let need):
            return "\(need.name) \(need.state.words), and that is over: somebody answered, or it went on by itself"

        case .held(let need, let phone, let by):
            return "\(need.name) \(need.state.words), and \(Self.phone(phone)) is not told for now: \(by.map(\.holds).joined(separator: ", and "))"

        case .waits(let need, let phone):
            return "\(need.name) \(need.state.words), and \(Self.phone(phone)) is not told for now: the first half a minute is not over"

        case .freed(let need, let phone, let settle):
            return "\(need.name) \(need.state.words): nobody is there any more, and \(Self.phone(phone)) is told \(settle > 0 ? "in \(Self.time(settle)), if nobody comes back" : "at once")"

        case .seen(let need, let phone, let who, let seen):
            return "\(need.name) \(need.state.words), and \(Self.phone(phone)) is not told: \(who.saw(by: seen))"

        case .dropped(let need, let phone, let who):
            return "\(need.name) \(need.state.words), and \(Self.phone(phone)) is never told, as its rules say: \(who.wasInUse) when it happened"

        case .sending(let need, let phone, let after, let isLongest):
            let why = isLongest ? ", though somebody is there, as its rules hold it for no longer" : ""

            return "\(need.name) \(need.state.words): \(Self.phone(phone)) is told now, \(Self.time(after)) after it began\(why)"

        case .withdrawn(let need, let phone, let why):
            return "\(need.name) \(need.state.words): the message to \(Self.phone(phone)) is taken back, \(why.words)"

        case .ended(let need, let phone, let outcome):
            return "\(need.map { "\($0.name) \($0.state.words)" } ?? "a test"): the message to \(Self.phone(phone)) \(outcome.words)"
        }
    }

    private static func phone(_ id: String) -> String {
        "phone \(id.prefix(8))"
    }

    private static func whose(_ phones: [String], of count: Int) -> String {
        phones.count < count ? ", by the rules of \(phones.map(phone).joined(separator: " and "))" : ""
    }

    static func time(_ milliseconds: Int) -> String {
        let seconds = (milliseconds + 500) / 1_000

        return seconds < 600 ? "\(seconds) s" : "\((seconds + 30) / 60) min"
    }

    private static func wishes(_ states: [String]) -> String {
        let known = [PushNeed.State.blocked, .error, .done].filter { states.contains($0.rawValue) }.map(\.wish)

        let others = states.filter { PushNeed.State(rawValue: $0) == nil }.map { "\"\(CatalogPushRules.word($0))\"" }
        let rest = others.isEmpty ? "" : " (not known here: \(others.joined(separator: ", ")))"

        guard let last = known.last else {
            return "of nothing\(rest)"
        }

        return "when a tab \(known.count > 1 ? "\(known.dropLast().joined(separator: ", ")) or " : "")\(last)\(rest)"
    }
}

nonisolated private extension PushNeed {
    var name: String {
        "tab \(session.prefix(8))\(record.isEmpty ? "" : " (a task in it)")"
    }
}

nonisolated extension PushNeed.State {
    var words: String {
        switch self {
        case .blocked: "needs you"
        case .error: "failed"
        case .done: "finished"
        }
    }

    fileprivate var wish: String {
        switch self {
        case .blocked: "needs you"
        case .error: "failed"
        case .done: "finished"
        }
    }
}

nonisolated private extension PushNews.Who {
    var name: String {
        let id = app.prefix(8)

        return switch kind {
        case CatalogClient.mac: "the Mac \(id)"
        case CatalogClient.iphone: "the iPhone \(id)"
        case CatalogClient.android: "the Android phone \(id)"
        default: "the app \(id)"
        }
    }

    private var isPhone: Bool {
        [CatalogClient.iphone, CatalogClient.android].contains(kind)
    }

    private var lastInput: String {
        sinceInput.map { ", last input \(PushNews.time($0)) ago" } ?? ""
    }

    var isThere: String {
        isPhone ? "has the app open" : "is in use\(lastInput)"
    }

    var wasInUse: String {
        "\(name) \(isPhone ? "had the app open" : "was in use")"
    }

    var isInUse: String {
        "\(name) \(isThere)"
    }

    var holds: String {
        isByItsScreen ? "\(name) has it on its screen" : isInUse
    }

    func isNotThere(_ left: PushNews.Left) -> String {
        switch left {
        case .quit: "quit Zutto"
        case .slept: "went to sleep"
        case .lost(let time): "is gone: its connection ended \(PushNews.time(time)) before"
        case .silent(let time): "is gone: nothing was heard of it for \(PushNews.time(time))"
        case .idle(let time): "is not in use any more: no input for \(PushNews.time(time))"
        case .facts: isPhone ? "has the app open no more" : "does not count as in use any more"
        }
    }

    func saw(by seen: PushRules.Seen) -> String {
        switch seen {
        case .visible: "it was seen on the screen of \(name)"
        case .input: "somebody used \(name) after it heard of it"
        case .inputVisible: "somebody used \(name) with the tab on its screen, after it heard of it"
        case .never: "it was seen"
        }
    }
}

nonisolated private extension PushNews.Withdrawn {
    var words: String {
        switch self {
        case .over: "as that is over"
        case .isBack: "as somebody is back"
        case .seen: "as somebody saw it"
        case .moreUrgent: "as something more urgent goes first"
        case .otherwiseReached: "as the phone is reached another way now"
        }
    }
}

nonisolated private extension PushOutcome {
    var words: String {
        switch self {
        case .sent: "is with the push server, which hands it to the phone"
        case .removed: "was refused: the phone took this machine off"
        case .unknownAddress: "was refused: the push server knows no way to the phone"
        case .refused: "was refused by the push server"
        case .unreachable: "did not go: the push server was not reached"
        case .noCertificates: "did not go: this machine has no certificates to check the push server with"
        }
    }
}
