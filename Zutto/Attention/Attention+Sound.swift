//
//  Attention+Sound.swift
//  Zutto
//

// The sound of each reason for attention: the setting that chooses it, and the sound it
// has until a setting does.

nonisolated extension Attention {
    /// The setting that chooses the sound for a reason, or for all of them with `nil`.
    static func soundSetting(for attention: Attention?) -> String {
        attention?.soundSetting ?? "attention-sound"
    }

    /// The setting that chooses the sound for this reason alone.
    var soundSetting: String {
        switch self {
        case .finished: "attention-sound-finished"
        case .failed: "attention-sound-failed"
        case .needsInput: "attention-sound-needs-input"
        }
    }

    /// The sound for this reason when no setting names one. Two reasons have a sound
    /// that comes with the app, in `Attention/Sounds`. A failure has a system sound.
    var defaultSound: AttentionSound {
        switch self {
        case .finished: .bundled("attention-finished")
        case .failed: .named("Basso")
        case .needsInput: .bundled("attention-needs-input")
        }
    }
}
