//
//  ClaudeSkillReducer.swift
//  Zutto
//

/// Applies an action to configuring Zutto through Claude Code and returns the effects
/// it calls for. The workspaces reducer hands these actions on to it.
///
/// The offer at launch is made once, remembered the moment it is shown, and only when
/// no other offer is made in this launch (`otherOfferIsMade`: Ghostty's settings, the
/// import of Claude Code sessions); otherwise it waits for a later launch.
///
/// - Returns: The effects, and the tab to open once everything for it is ready. Opening
///   it is the window's.
nonisolated func claudeSkillReduce(
    phase: inout ClaudeSkillPhase,
    action: ClaudeSkillAction,
    otherOfferIsMade: Bool
) -> (effects: [ClaudeSkillEffect], tab: ClaudeSkillTab?) {
    if case .tabReady(let tab) = action {
        return ([], tab)
    }

    return (reduce(phase: &phase, action: action, otherOfferIsMade: otherOfferIsMade), nil)
}

private nonisolated func reduce(phase: inout ClaudeSkillPhase, action: ClaudeSkillAction, otherOfferIsMade: Bool) -> [ClaudeSkillEffect] {
    switch action {
    case .launchChecked(let offerIsDue):
        guard offerIsDue, !otherOfferIsMade, phase == .idle else {
            return []
        }

        phase = .offered

        return [.rememberOffer]

    case .requested:
        guard phase == .idle else {
            return []
        }

        return [.check]

    case .checked(let claudeIsFound, let skillIsInstalled):
        guard phase == .idle else {
            return []
        }

        guard claudeIsFound else {
            phase = .claudeMissing

            return []
        }

        guard skillIsInstalled else {
            phase = .offered

            return []
        }

        return [.prepareTab]

    case .accepted:
        guard phase == .offered else {
            return []
        }

        phase = .idle

        return [.install]

    case .openedAnyway:
        guard phase == .claudeMissing else {
            return []
        }

        phase = .idle

        return [.install]

    case .declined:
        if phase == .offered {
            phase = .idle
        }

        return []

    case .missingDismissed:
        if phase == .claudeMissing {
            phase = .idle
        }

        return []

    case .installed:
        return [.prepareTab]

    case .tabReady:
        return []

    case .failed(let message):
        phase = .failed(message: message)

        return []

    case .failureDismissed:
        if case .failed = phase {
            phase = .idle
        }

        if phase == .tabNotOpened {
            phase = .idle
        }

        return []
    }
}
