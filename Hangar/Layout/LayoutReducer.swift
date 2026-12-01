//
//  LayoutReducer.swift
//  Hangar
//

/// Applies an action to where the window is with its saved layout, and returns the side
/// effects it calls for. The workspaces reducer hands these actions on to it.
///
/// The layout is read once, when the window appears. From then until the app quits,
/// whatever changes in it is saved a moment later, so that several changes in quick
/// succession end in one save. A save takes two steps: first the question where every
/// shell is, then, with the answer, the save itself. Quitting saves at once.
///
/// - Parameter tabs: Every tab of the window, whose shells a save asks about.
/// - Returns: The effects, and what the window is to do to its workspaces.
nonisolated func layoutReduce(
    phase: inout LayoutPhase,
    tabs: [WorkspaceTab.ID],
    action: LayoutAction
) -> (effects: [LayoutEffect], step: LayoutStep?) {
    switch action {
    case .loaded(let layout):
        guard phase == .idle else {
            return ([], nil)
        }

        phase = .loaded

        return ([], .restore(layout))

    case .loadFailed(let message):
        guard phase == .idle else {
            return ([], nil)
        }

        phase = .failed(message: message)

        return ([], .startEmpty)

    case .leftAlone(let message):
        guard phase == .idle else {
            return ([], nil)
        }

        phase = .suspended(message: message)

        return ([], .startEmpty)

    case .saveDue:
        guard phase.isSaving else {
            return ([], nil)
        }

        return ([.checkDirectories(tabs)], nil)

    case .directoriesChecked(let directories):
        switch phase {
        case .idle, .off, .suspended, .closed:
            return ([], nil)

        case .closing:
            phase = .closed

        case .loaded, .failed:
            break
        }

        return ([], .save(directories: directories))

    case .saved:
        if case .failed = phase {
            phase = .loaded
        }

        return ([], nil)

    case .saveFailed(let message):
        guard phase.isSaving else {
            return ([], nil)
        }

        phase = .failed(message: message)

        return ([], nil)
    }
}

/// The window came on screen. The first time, it reads the layout saved by the last
/// launch, or starts empty when the settings keep no layout. Any later time changes
/// nothing.
nonisolated func beginLayout(
    phase: inout LayoutPhase,
    keepingLayout: Bool
) -> (effects: [LayoutEffect], step: LayoutStep?) {
    guard phase == .idle else {
        return ([], nil)
    }

    guard keepingLayout else {
        phase = .off

        return ([], .startEmpty)
    }

    return ([.load], nil)
}

/// The app is about to quit. The layout is saved one last time, at once, and from then
/// on nothing is, so that whatever still closes on the way out is not forgotten. A save
/// that was waiting is not made after it.
nonisolated func endLayout(phase: inout LayoutPhase, tabs: [WorkspaceTab.ID]) -> [LayoutEffect] {
    guard phase.isSaving else {
        phase = .closed

        return []
    }

    phase = .closing

    return [.cancelSave, .checkDirectories(tabs)]
}

/// What a change of the "keep the layout" setting does while the app runs. Turning it
/// off stops the saving; turning it on starts saving what is on screen. Before the
/// window has appeared, and once the app is quitting, the setting changes nothing.
nonisolated func layoutPhase(_ phase: LayoutPhase, keepingLayout: Bool) -> LayoutPhase {
    switch phase {
    case .off where keepingLayout:
        .loaded

    case .loaded where !keepingLayout, .failed where !keepingLayout:
        .off

    default:
        phase
    }
}
