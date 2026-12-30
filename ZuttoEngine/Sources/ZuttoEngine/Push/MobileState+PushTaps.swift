//
//  MobileState+PushTaps.swift
//  ZuttoEngine
//

internal import ZuttoClient
internal import ZuttoPush

// A notification that was tapped, and the ones that go as the person looks at their tab.

nonisolated extension MobileState {
    /// Finds out what the notification that was tapped leads to, once the keys and the
    /// machines are known. The message is opened here also when the extension could not, as
    /// before the phone was unlocked.
    mutating func followTap() {
        guard let tap = push.tap else {
            return
        }

        guard !push.keys.isAwaited, machines.isRead else {
            push.target = .awaited

            return
        }

        push.tap = nil
        push.target = target(of: tap)
    }

    private mutating func target(of tap: PushTap) -> NotificationTarget {
        guard let (machine, content) = tap.envelope.flatMap(message), machines.record(machine) != nil else {
            return .list
        }

        guard content.kind != .test else {
            return .notifications
        }

        guard let session = content.session else {
            return .list
        }

        let tab = WorkspaceTab.ID(machine: machine, session: session)

        let facts = facts(of: tab)

        guard facts.isGone else {
            return .tab(tab)
        }

        guard !facts.isConnected else {
            return .closedTab
        }

        push.expected = tab

        return .tab(tab)
    }

    /// Once the machine is connected its list is the present one, and says whether the tab of
    /// a notification is there.
    mutating func followExpectedTab() {
        if let expected = push.expected, facts(of: expected).isConnected || machines.record(expected.machine) == nil {
            push.expected = nil
        }
    }

    /// The tab the person looks at: it is attached, and the app is in front.
    private var watched: WorkspaceTab.ID? {
        guard isThere, let open = tab.open, open.attachment.phase == .attached else {
            return nil
        }

        return open.id
    }

    /// Takes the notification about a tab away once the person looks at the tab.
    mutating func followWatchedTab() -> [PushEffect] {
        guard push.isOn, push.isRead, watched != push.watched else {
            return []
        }

        push.watched = watched

        guard let watched, let keys = keys(for: watched) else {
            return []
        }

        return [.takeNoticeAway(keys.noticeID(session: watched.session))]
    }

    /// The keys that a message about a tab is sealed for: those of the machine's first name,
    /// under which its agent was told of this phone.
    private func keys(for tab: WorkspaceTab.ID) -> PushKeys? {
        let machine = sameAs[tab.machine] ?? tab.machine

        return push.shared.machines.first { $0.machine == machine.rawValue }?.keys
    }

    /// What is shown of a notification that arrives while the app is in front.
    func showing(of envelope: PushEnvelope?) -> NotificationShowing {
        guard let (machine, content) = envelope.flatMap(message) else {
            return .banner
        }

        if content.kind == .test {
            return .bannerWithSound
        }

        // The person sees it happen.
        if let watched, watched.session == content.session, (sameAs[watched.machine] ?? watched.machine) == machine {
            return .nothing
        }

        return .banner
    }
}
