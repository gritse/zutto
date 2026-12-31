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
        followWaitingTab()

        guard let tap = push.taps.tap else {
            return
        }

        guard !push.keys.isAwaited, machines.isRead else {
            push.taps.target = .awaited

            return
        }

        push.taps.tap = nil
        push.taps.waiting = nil
        push.taps.target = target(of: tap)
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

        if let connected = connectedNames(of: tab) {
            return connected
        }

        // Nothing is connected: the tab's screen says so, and any of its names may be reached.
        push.taps.waiting = tab
        push.taps.wasOpened = false

        if facts(of: tab).isGone {
            push.taps.expected = tab
        }

        return .tab(tab)
    }

    /// Where the tab is under a name of its machine that is connected, its own before others;
    /// `nil` while none is. The list there is the present one, so that a tab that is not in it
    /// was closed.
    private func connectedNames(of tab: WorkspaceTab.ID) -> NotificationTarget? {
        let names = names(of: tab.machine, sameAs: sameAs)
        let tabs = ([tab.machine] + names.filter { $0 != tab.machine }).map { WorkspaceTab.ID(machine: $0, session: tab.session) }

        guard let connected = tabs.first(where: { facts(of: $0).isConnected }) else {
            return nil
        }

        return facts(of: connected).isGone ? .closedTab : .tab(connected)
    }

    /// The machine of the tab a notification led to is still not reached: once another name of
    /// the same computer is, the tab is opened there, unless the person went elsewhere.
    private mutating func followWaitingTab() {
        guard let waiting = push.taps.waiting, push.taps.target == nil else {
            return
        }

        if tab.open?.id == waiting {
            push.taps.wasOpened = true
        } else if push.taps.wasOpened {
            push.taps.waiting = nil

            return
        }

        guard let connected = connectedNames(of: waiting) else {
            return
        }

        push.taps.waiting = nil

        if connected != .tab(waiting), !facts(of: waiting).isConnected {
            push.taps.expected = nil
            push.taps.target = connected
        }
    }

    /// Once the machine is connected its list is the present one, and says whether the tab of
    /// a notification is there.
    mutating func followExpectedTab() {
        if let expected = push.taps.expected, facts(of: expected).isConnected || machines.record(expected.machine) == nil {
            push.taps.expected = nil
        }
    }

    /// The tab the person looks at: nothing covers its terminal (`TerminalCover`), its screen does
    /// not hide it, as behind the cards of the tabs, the app is in front and active, and no sheet
    /// is over it. Its agent is told so, and what its program finished at is seen. Under Control Centre or Notification Centre they do not look: the machine's agent
    /// was told so and may send what it held, which counts as told then, and shown nowhere it
    /// would be lost.
    var watched: WorkspaceTab.ID? {
        guard isThere, push.client.isInFront, !push.taps.isUnderASheet, let open = tab.open, tab.isOnTheScreen,
              TerminalShown(open, facts(of: open.id)).cover == nil else {
            return nil
        }

        return open.id
    }

    /// The same, once it was on the screen for a second (`PushClient.glance`): what the machines'
    /// agents are told, and all that follows for a notification. The dot of a tab goes by the
    /// glance: it is there to be looked at, and costs nobody a question.
    ///
    /// Until then a notification about the tab is shown, as its agent counts it as told, and one
    /// that is there already stays.
    var lookedAt: WorkspaceTab.ID? {
        push.client.hasLooked && push.client.onScreen == watched ? watched : nil
    }

    /// Takes the notification about a tab away once the person looks at the tab: under each name
    /// of its machine, as its agent may have told this phone under any.
    mutating func followWatchedTab() -> [PushEffect] {
        guard push.isOn, push.isRead, lookedAt != push.taps.watched else {
            return []
        }

        push.taps.watched = lookedAt

        guard let lookedAt else {
            return []
        }

        return names(of: lookedAt.machine, sameAs: sameAs).compactMap { name in
            push.shared.machines.first { $0.machine == name.rawValue }?.keys
        }
        .map { .takeNoticeAway($0.noticeID(session: lookedAt.session)) }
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
        if let lookedAt, lookedAt.session == content.session, names(of: lookedAt.machine, sameAs: sameAs).contains(machine), !isToldAnyway(content) {
            return .nothing
        }

        return .banner
    }

    /// Whether the rules have the person told of something that is on their screen: always, or as
    /// it was held for as long as it is at most. The agent counts it as told either way, so
    /// shown nowhere it would be lost.
    private func isToldAnyway(_ content: PushContent) -> Bool {
        let rules = NotificationRules(push.usedRules)

        let event: NotificationRules.Event? = switch content.kind.rawValue {
        case PushFile.failed: rules.failed
        case PushFile.finished: rules.finished
        case PushFile.standardStates[0]: rules.needsYou
        default: nil
        }

        guard let event else {
            return false
        }

        if event.onPhone == .tells {
            return true
        }

        // Both by the machine's clock.
        guard let longest = event.longest, let began = content.began else {
            return false
        }

        return content.at - began >= longest * 1_000
    }
}
