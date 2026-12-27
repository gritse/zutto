//
//  TabState+Telling.swift
//  ZuttoEngine
//

internal import ZuttoClient

// Telling the open tab's attachment what happened, and making what it asks for
// effects of the tab. What the rest of the state means for the tab is said through
// these: `mobileReduce` calls them, as does the tab's own reducer.

nonisolated extension TabState {
    /// The open tab is shown, which attaches one that waits and can attach. Said
    /// after every action, as it changes nothing for a tab that does not wait.
    mutating func show(_ facts: TabFacts) -> [TabEffect] {
        guard open != nil, host != nil, facts.isThere else {
            return []
        }

        return tell(facts) { $0.show(sessionRuns: facts.canAttach) }
    }

    /// The app is left. The tab's session is told `close`, so that other Zuttos see
    /// it free, before the links close: an attached tab keeps its last picture and
    /// waits, as one whose machine went away, and one still attaching is put back to
    /// wait to be shown.
    mutating func leave(_ facts: TabFacts) -> [TabEffect] {
        guard let open else {
            return []
        }

        var effects: [TabEffect] = []

        switch open.attachment.phase {
        case .attached:
            effects = tell(facts) { $0.machineWentAway() }

        case .rejoining:
            effects = tell(facts) { $0.putAway() }

        case .unattached, .detached, .reconnecting, .lost:
            break
        }

        // A tab that waits for its machine has no connection while the app is away.
        if self.open?.attachment.phase.isReconnecting == true, let attach = self.open?.attach {
            self.open?.attach = nil
            effects.append(.letGo(attach: attach))
        }

        self.open?.isSlow = false

        return effects
    }

    /// The open tab is no longer in its machine's list, or its machine is no longer
    /// listed: it lets go of its session. Its surface stays in sight, covered.
    mutating func letGoOfWhatWent(_ facts: TabFacts) -> [TabEffect] {
        guard open != nil, facts.isGone else {
            return []
        }

        return tell(facts) { $0.putAway() }
    }

    /// Attaches the open tab anew, as the person's Try Again: an attach that is
    /// under way is given up, and a tab that lost its session waits to be shown,
    /// which is at once. Trying again alone would keep a client that does not answer.
    mutating func attachAnew(_ facts: TabFacts) -> [TabEffect] {
        if open?.attachment.phase == .rejoining {
            return tell(facts) { $0.putAway() }
        }

        return tell(facts) { $0.tryAgain() }
    }

    /// Tells the open tab's attachment what happened, and makes what it asks for
    /// effects of the tab.
    mutating func tell(_ facts: TabFacts, _ happened: (inout SessionAttachment) -> [SessionAttachmentEffect]) -> [TabEffect] {
        guard var open else {
            return []
        }

        let asked = happened(&open.attachment)
        var effects: [TabEffect] = []

        for effect in asked {
            switch effect {
            case .attach(let takingBack):
                // Never a second client beside one that is there.
                guard open.attach == nil else {
                    continue
                }

                // And no view where no surface is in sight. The attachment is put
                // back to wait to be shown: left as it is, it would say that an
                // attach is under way which nobody makes, and never ask again.
                guard let host else {
                    _ = open.attachment.putAway()

                    continue
                }

                attaches += 1
                open.attach = attaches
                open.isSlow = false
                open.takesBack = takingBack

                effects.append(.attach(TabAttach(
                    number: attaches,
                    tab: open.id,
                    socket: facts.socket,
                    system: facts.system,
                    zutto: facts.zutto,
                    takingBack: takingBack,
                    surface: host
                )))

                effects.append(.slowLater(attach: attaches))

            case .letGo:
                if let attach = open.attach {
                    open.attach = nil
                    effects.append(.letGo(attach: attach))
                }

            // Which attach takes what is typed follows from the state after every
            // action (`MobileState.inputTaker`).
            case .refuseTyping:
                break

            case .attachLater:
                effects.append(.attachLater(open.id))
            }
        }

        if open.attachment.phase != .rejoining {
            open.isSlow = false
        }

        self.open = open

        return effects
    }

    /// Keeps what an attach says may not have arrived in its tab, beside what
    /// another attach of the tab said: the two come in either order, as the machine
    /// is asked for several seconds how an attach ended that was let go of, and the
    /// tab may be open again and typed into meanwhile.
    mutating func doubt(_ input: DoubtfulInput?, ofAttach attach: Int, in id: WorkspaceTab.ID) {
        guard let input else {
            return
        }

        if doubts[id] == nil {
            doubts[id] = TabDoubt(input, ofAttach: attach)
        } else {
            doubts[id]?.add(input, ofAttach: attach)
        }
    }
}
