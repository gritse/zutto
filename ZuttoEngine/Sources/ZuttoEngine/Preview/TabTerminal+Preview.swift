//
//  TabTerminal+Preview.swift
//  ZuttoEngine
//

extension TabTerminal {
    /// A made-up terminal for a preview: of a made-up store of its own, which it holds. Put into a
    /// `TerminalSurface` it shows a recorded screen in whatever grid the surface has, and echoes what is typed;
    /// without a surface it says the same of itself, for a preview of a key row or a notice alone.
    ///
    /// What covers it is reached by its cause, as every standing of a made-up machine is: another Zutto shows its
    /// tab for `.shownElsewhere`, its session says nothing for `.opening`, its machine is not reached for
    /// `.reconnecting`. So its buttons work: `showHere()` takes the tab back, `startAgain()` starts it.
    ///
    /// Like `ZuttoStore.preview(_:)`, only a Debug build has its data: in a Release build it is a terminal of a store
    /// of nothing, covered with `.gone`.
    ///
    /// - Parameters:
    ///   - screen: What it shows.
    ///   - cover: What lies over it. A `TerminalFailure`'s kind is reached, with the engine's own words; but
    ///     `.tooManySessions`, which the engine says only after tries of its own, and which shows as a tab that
    ///     waits for its machine.
    ///   - hasPicture: Whether there is a last picture under a cover: the tab was attached before what covers it
    ///     happened. A tab that is `.gone` has none, nor one whose machine is in a trouble of its Zutto there
    ///     alone, which ends no attached tab.
    ///   - isConnectionInDoubt: Whether its machine's connection is being proven, without a cover: what is typed
    ///     meanwhile is refused, as `takesInput` then says.
    ///   - holdsControl: Whether `ctrl` is held for the next key.
    ///   - doubtfulInput: What was typed before and may not have arrived.
    ///   - messageInDoubt: A message that was sent before and may not have arrived.
    public static func preview(
        _ screen: PreviewScreen = .claudeCode,
        cover: TerminalCover? = nil,
        hasPicture: Bool = true,
        isConnectionInDoubt: Bool = false,
        holdsControl: Bool = false,
        doubtfulInput: DoubtfulInput? = nil,
        messageInDoubt: String? = nil
    ) -> TabTerminal {
        #if DEBUG
        let terminal = PlayedWorld.terminal(
            showing: screen,
            cover: cover,
            hasPicture: hasPicture,
            isConnectionInDoubt: isConnectionInDoubt,
            doubtfulInput: doubtfulInput,
            messageInDoubt: messageInDoubt
        )
        #else
        let store = ZuttoStore.preview([])
        let terminal = store.terminal(for: WorkspaceTab.ID(machine: Machine.ID(rawValue: ""), session: ""))

        terminal.kept = store
        #endif

        terminal.holdsControl = holdsControl

        return terminal
    }
}
