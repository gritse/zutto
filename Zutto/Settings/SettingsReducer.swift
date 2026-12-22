//
//  SettingsReducer.swift
//  Zutto
//

/// Applies an action to the settings window's part of the state and returns the side
/// effects it calls for. The workspaces reducer hands these actions on to it.
///
/// A change Zutto could not read back is dropped (`ConfigEdit.isValid`), so that nothing
/// unreadable is ever written.
///
/// - Parameter keybindings: What the keys do now.
/// - Returns: The effects, and whether the config was just changed: the window then
///   reads it again.
nonisolated func settingsReduce(
    settings: inout SettingsState,
    action: SettingsAction,
    keybindings: Keybindings
) -> (effects: [SettingsEffect], didWrite: Bool) {
    switch action {
    case .openRequested:
        settings.windowRequest = .open

    case .closeRequested:
        settings.windowRequest = .close

    case .windowRequestDone:
        settings.windowRequest = nil

    case .windowKeyChanged(isKey: true):
        settings.isWindowInFront = true

        // A theme, a font or a sound may have come or gone since the last time.
        return ([.listChoices], false)

    case .choicesListed(let choices):
        settings.choices = choices

    case .windowKeyChanged(isKey: false), .pauseEnded:
        return (writeDrafts(in: &settings), false)

    case .windowClosed:
        settings.isWindowInFront = false
        settings.windowRequest = nil
        settings.keyTakeover = nil

        return (writeDrafts(in: &settings) + [.closeColorPanel], false)

    // A question nobody answered goes with the tab it was asked in.
    case .paneLeft:
        settings.keyTakeover = nil

        return ([.closeColorPanel], false)

    case .changed(let edits):
        guard !edits.isEmpty, edits.allSatisfy(\.isValid) else {
            return ([], false)
        }

        return (writeDrafts(in: &settings, followedBy: edits), false)

    case .soundChosen(let edits, let sound):
        guard !edits.isEmpty, edits.allSatisfy(\.isValid) else {
            return ([], false)
        }

        return (writeDrafts(in: &settings, followedBy: edits, heard: sound), false)

    case .adjusted(let edits):
        guard !edits.isEmpty, edits.allSatisfy(\.isValid) else {
            return ([], false)
        }

        settings.drafts.removeAll { draft in edits.contains { $0.isAboutTheSame(as: draft) } }
        settings.drafts += edits

        return ([.writeAfterPause], false)

    case .keysRecorded(let stroke, let command):
        guard stroke != keybindings[command], ConfigEdit.setKeys(stroke, of: command).isValid else {
            return ([], false)
        }

        // Keys do one thing: the person says whether these are to do another from now on.
        if let stroke, let takeover = KeyTakeover(of: stroke, for: command, in: keybindings) {
            settings.keyTakeover = takeover

            return ([], false)
        }

        return (writeDrafts(in: &settings, followedBy: [.setKeys(stroke, of: command)]), false)

    case .takeoverAccepted:
        guard let takeover = settings.keyTakeover else {
            return ([], false)
        }

        settings.keyTakeover = nil

        return (writeDrafts(in: &settings, followedBy: [.setKeys(takeover.stroke, of: takeover.command)]), false)

    case .takeoverDeclined:
        settings.keyTakeover = nil

    case .written:
        return ([], true)

    case .writeFailed(let message):
        settings.failure = message

    case .failureDismissed:
        settings.failure = nil
    }

    return ([], false)
}

/// Writes what was not written yet, and what came after it. From then on the controls
/// show what the file says, also when the write fails. A pause that is still waited for
/// ends with nothing to write.
nonisolated func writeDrafts(
    in settings: inout SettingsState,
    followedBy edits: [ConfigEdit] = [],
    heard sound: AttentionSound? = nil
) -> [SettingsEffect] {
    let edits = settings.drafts + edits

    settings.drafts = []

    return edits.isEmpty ? [] : [.write(edits, heard: sound)]
}
