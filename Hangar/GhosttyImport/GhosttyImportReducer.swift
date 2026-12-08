//
//  GhosttyImportReducer.swift
//  Hangar
//

/// Applies an action to the offer to copy the person's Ghostty settings and returns the
/// side effects it calls for. The workspaces reducer hands these actions on to it.
///
/// The question is remembered as asked the moment it is shown, so that it is asked once
/// whatever the person does with it: "Not Now" writes nothing, and it still does not
/// come back.
///
/// - Returns: The effects, and whether the settings were just copied. Reading them is
///   the window's, which reads its settings again then.
nonisolated func ghosttyImportReduce(
    phase: inout GhosttyImportPhase,
    action: GhosttyImportAction
) -> (effects: [GhosttyImportEffect], didCopy: Bool) {
    let didCopy = if case .copied = action { true } else { false }

    return (reduce(phase: &phase, action: action), didCopy)
}

private nonisolated func reduce(phase: inout GhosttyImportPhase, action: GhosttyImportAction) -> [GhosttyImportEffect] {
    switch action {
    case .checked(let isAvailable):
        guard isAvailable, phase == .idle else {
            return []
        }

        phase = .offered

        return [.rememberOffer]

    case .accepted:
        guard phase == .offered else {
            return []
        }

        phase = .idle

        return [.copy]

    case .declined:
        guard phase == .offered else {
            return []
        }

        phase = .idle

        return []

    case .copied(let summary):
        phase = .copied(summary)

        return []

    case .summaryDismissed:
        guard case .copied = phase else {
            return []
        }

        phase = .idle

        return []

    case .failed(let message):
        phase = .failed(message: message)

        return []

    case .failureDismissed:
        guard case .failed = phase else {
            return []
        }

        phase = .idle

        return []
    }
}
