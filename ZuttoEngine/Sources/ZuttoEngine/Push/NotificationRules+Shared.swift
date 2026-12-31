//
//  NotificationRules+Shared.swift
//  ZuttoEngine
//

internal import ZuttoProtocol

// The person's words for the rules that the machines' agents go by (`CatalogPushRules`), and back.
// Everything these say nothing of, as how long an app counts that says nothing, stays usual.

nonisolated extension NotificationRules {
    /// The rules a phone has unless somebody changed them.
    public static let usual = NotificationRules(CatalogPushRules.usual)

    /// What is left out, or not known here, is as usual.
    init(_ rules: CatalogPushRules) {
        needsYou = Event(rules, PushFile.standardStates[0])
        failed = Event(rules, PushFile.failed)
        finished = Event(rules, PushFile.finished)
        atMac = AtMac(rules.apps?[CatalogClient.mac]?.active) ?? AtMac(CatalogPushRules.usual.apps?[CatalogClient.mac]?.active) ?? AtMac(idle: 120)
        settle = rules.settle ?? CatalogPushRules.usual.settle ?? 0
    }

    /// As the agents are handed them; `nil` for the usual ones, which are nowhere written down.
    var shared: CatalogPushRules? {
        guard !areUsual else {
            return nil
        }

        var rules = CatalogPushRules.usual

        rules.settle = settle
        rules.apps?[CatalogClient.mac]?.active = atMac.entries

        for (state, event) in [(PushFile.standardStates[0], needsYou), (PushFile.failed, failed), (PushFile.finished, finished)] {
            let usual = rules.states?[state]

            rules.states?[state] = event.shared(over: usual)
        }

        return rules
    }
}

nonisolated extension NotificationRules.Event {
    init(_ rules: CatalogPushRules, _ state: String) {
        let kept = rules.states?[state]
        let usual = CatalogPushRules.usual.states?[state]

        func meanwhile(_ kind: String) -> NotificationRules.Meanwhile {
            NotificationRules.Meanwhile(kept?.whileActive?[kind]) ?? NotificationRules.Meanwhile(usual?.whileActive?[kind]) ?? .tells
        }

        func seen(_ kind: String) -> NotificationRules.Seen {
            NotificationRules.Seen(kept?.seen?[kind]) ?? NotificationRules.Seen(usual?.seen?[kind]) ?? .never
        }

        wait = kept?.wait ?? usual?.wait ?? 0
        atMac = meanwhile(CatalogClient.mac)
        onPhone = meanwhile(CatalogClient.iphone)
        seenAtMac = seen(CatalogClient.mac)
        seenOnPhone = seen(CatalogClient.iphone)
        ownAtMac = NotificationRules.AtMac(kept?.active?[CatalogClient.mac])
        longest = kept?.longest
    }

    /// What these say, and of other kinds of app, as an Android phone, what the usual ones do.
    func shared(over usual: CatalogPushRules.State?) -> CatalogPushRules.State {
        var state = usual ?? CatalogPushRules.State()

        state.wait = wait
        state.active = ownAtMac.map { [CatalogClient.mac: $0.entries] }
        state.longest = longest
        state.whileActive = state.whileActive ?? [:]
        state.whileActive?[CatalogClient.mac] = atMac.shared.rawValue
        state.whileActive?[CatalogClient.iphone] = onPhone.shared.rawValue
        state.seen = state.seen ?? [:]
        state.seen?[CatalogClient.mac] = seenAtMac.shared.rawValue
        state.seen?[CatalogClient.iphone] = seenOnPhone.shared.rawValue

        return state
    }
}

nonisolated extension NotificationRules.AtMac {
    /// Of several conditions the first is read, as this app writes one alone.
    init?(_ entries: [CatalogPushRules.App.Entry]?) {
        guard let entry = entries?.first else {
            return nil
        }

        if case .within(let seconds) = entry[CatalogClient.idle] {
            idle = seconds
        } else {
            idle = nil
        }

        onlyInFront = entry[CatalogClient.front] == .isSo(true)
    }

    var entries: [CatalogPushRules.App.Entry] {
        var entry: CatalogPushRules.App.Entry = [:]

        entry[CatalogClient.idle] = idle.map(CatalogPushRules.Condition.within)
        entry[CatalogClient.front] = onlyInFront ? .isSo(true) : nil

        return [entry]
    }
}

nonisolated extension NotificationRules.Meanwhile {
    init?(_ word: String?) {
        switch word.flatMap(CatalogPushRules.Act.init) {
        case .hold: self = .waits
        case .holdVisible: self = .waitsOnScreen
        case .send: self = .tells
        case .drop: self = .never
        case nil: return nil
        }
    }

    var shared: CatalogPushRules.Act {
        switch self {
        case .waits: .hold
        case .waitsOnScreen: .holdVisible
        case .tells: .send
        case .never: .drop
        }
    }
}

nonisolated extension NotificationRules.Seen {
    init?(_ word: String?) {
        switch word.flatMap(CatalogPushRules.Seen.init) {
        case .input: self = .byInput
        case .visible: self = .onScreen
        case .inputVisible: self = .byInputOnScreen
        case .never: self = .never
        case nil: return nil
        }
    }

    var shared: CatalogPushRules.Seen {
        switch self {
        case .never: .never
        case .byInput: .input
        case .onScreen: .visible
        case .byInputOnScreen: .inputVisible
        }
    }
}
