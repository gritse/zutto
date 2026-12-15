//
//  UpdateSettings.swift
//  Zutto
//

/// What the updater goes by, as the config says it: `auto-update` and
/// `auto-update-channel`.
nonisolated struct UpdateSettings: Equatable, Sendable {
    /// Whether Zutto looks for a new version by itself, once a day.
    var checksAutomatically = true

    /// Which versions are offered.
    var channel = UpdateChannel.stable

    /// The channels of the appcast besides the default one, which Sparkle always
    /// includes: none for stable, `beta` for beta.
    var allowedChannels: Set<String> {
        switch channel {
        case .stable: []
        case .beta: [UpdateChannel.beta.rawValue]
        }
    }

    /// Whether a look at the appcast may go ahead. The person's own always does; one
    /// Sparkle starts by itself only while the settings say so.
    func allows(_ kind: UpdateCheckKind) -> Bool {
        switch kind {
        case .byHand: true
        case .scheduled: checksAutomatically
        }
    }
}
