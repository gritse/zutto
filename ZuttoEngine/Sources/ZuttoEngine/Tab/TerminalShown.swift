//
//  TerminalShown.swift
//  ZuttoEngine
//

internal import Foundation
internal import ZuttoClient

/// What a tab's terminal says, as plain values made from the state: everything of
/// its object that `Showing` writes. What is typed, the grid and the keyboard never
/// go through the state.
nonisolated struct TerminalShown: Equatable, Sendable {
    var cover: TerminalCover?
    var hasPicture = false
    var takesInput = false
    var doubtful: DoubtfulInput?

    /// - Parameters:
    ///   - open: The tab as the open one, or `nil` for a tab that is not open.
    ///   - facts: What the rest of the state says of the tab.
    init(_ open: OpenTab?, _ facts: TabFacts) {
        cover = TerminalCover.over(
            open?.attachment.phase ?? .unattached,
            isSlow: open?.isSlow == true,
            takesBack: open?.takesBack == true,
            facts
        )
        hasPicture = open?.hasPicture == true

        // What covers the terminal means no input: nothing is typed into a terminal
        // the person cannot see. Without a cover it is refused only while the
        // machine's link is in doubt.
        takesInput = cover == nil && open?.attach != nil && facts.isLinkSure
    }
}

nonisolated extension TerminalShown {
    /// What the terminal of a tab says, as the state has it.
    init(of id: WorkspaceTab.ID, in state: MobileState) {
        self.init(state.tab.open?.id == id ? state.tab.open : nil, state.facts(of: id))

        // Kept by the tab, also while it is not open.
        doubtful = state.tab.doubts[id]
    }
}

nonisolated extension OpenTab {
    /// Whether what is typed into the tab is sent: nothing covers its terminal,
    /// which says that it is attached, its session runs and the app is in front, and
    /// its machine's link is not in doubt.
    func takesInput(_ facts: TabFacts) -> Bool {
        TerminalShown(self, facts).takesInput
    }
}

nonisolated extension TerminalCover {
    /// What lies over a tab's terminal: one value from one function, the first of
    /// these that holds.
    ///
    /// | | What holds | The cover |
    /// |---|---|---|
    /// | 1 | Its machine is not listed, or the machine's list is known and the tab is not in it | `gone` |
    /// | 2 | Its session ended, and is not being started again; or its shell ended under this tab, and its machine has not said yet what became of the session | `ended` |
    /// | 3 | Another Zutto took it | `shownElsewhere` |
    /// | 4 | Its session speaks another version | `failed(.olderVersion)`, `failed(.thisAppTooOld)` |
    /// | 5 | The app is away; or the tab waits for its machine; or it is not attached and its machine is not connected | `reconnecting`, with the machine's trouble |
    /// | 6 | It lost its session otherwise | `failed` |
    /// | 7 | It waits to attach, or attaches, not taking the session back, and its machine's agent said last that another Zutto shows it | `shownElsewhere` |
    /// | 8 | It waits to attach, or attaches | `opening` |
    /// | 9 | It is attached | none |
    ///
    /// A tab that is not open is one that waits to attach. Row 7 says what the session is
    /// about to answer, half a second before it does, so that no picture stands there as if
    /// the tab were free. When the session says otherwise the tab is attached, and nothing
    /// covers it.
    static func over(_ phase: SessionAttachmentPhase, isSlow: Bool, takesBack: Bool, _ facts: TabFacts) -> TerminalCover? {
        if facts.isGone {
            return .gone
        }

        if let ending = facts.ending {
            return .ended(ending)
        }

        if phase == .lost(.sessionEnded) {
            return .ended(.unknown)
        }

        if phase == .lost(.replaced) {
            return .shownElsewhere
        }

        if case .lost(let loss) = phase, loss == .olderVersion || loss == .otherVersion {
            return .failed(TerminalFailure(loss: loss))
        }

        if !facts.isThere {
            return .reconnecting(nil)
        }

        if phase.isReconnecting || phase != .attached && !facts.isConnected {
            return .reconnecting(facts.trouble)
        }

        switch phase {
        case .lost(let loss): return .failed(TerminalFailure(loss: loss))
        case .unattached, .rejoining, .detached, .reconnecting: return facts.isShownElsewhere && !takesBack ? .shownElsewhere : .opening(isSlow: isSlow)
        case .attached: return nil
        }
    }
}

nonisolated extension TerminalCover {
    /// What a terminal says in its own lines when its session is lost, under
    /// whatever covers it.
    static func words(of loss: SessionLoss) -> LocalizedStringResource {
        switch loss {
        case .replaced:
            .engine("Another Zutto shows this tab now.")

        case .sessionEnded:
            WorkspaceTab.Ending.unknown.explanation

        case .couldNotStart, .couldNotReach, .connectionLost, .noAnswer, .unreachable, .protocolError, .olderVersion, .otherVersion:
            TerminalFailure(loss: loss).explanation
        }
    }
}

nonisolated extension TerminalFailure {
    /// Why a tab could not attach, as a screen is told.
    init(loss: SessionLoss) {
        switch loss {
        case .noAnswer:
            self.init(.noAnswer)

        case .couldNotReach(.sessionsRefused):
            self.init(.tooManySessions)

        case .olderVersion:
            self.init(.olderVersion)

        case .otherVersion:
            self.init(.thisAppTooOld)

        case .unreachable, .couldNotStart:
            self.init(.notStarted)

        case .couldNotReach, .connectionLost, .sessionEnded, .protocolError, .replaced:
            self.init(.connectionFailed)
        }
    }
}
