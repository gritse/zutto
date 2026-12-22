//
//  AttentionSound.swift
//  Zutto
//

/// A sound that says a tab asks for attention, in the words of the `attention-sound`
/// settings.
nonisolated enum AttentionSound: Equatable, Sendable {
    /// A sound that comes with the app, by the name of its file without the extension.
    case bundled(String)

    /// One of the system's alert sounds, by its name, such as `Glass`.
    case named(String)

    /// A sound file, by its path. The path may start with `~`.
    case file(String)

    /// The words of the settings for no sound, and for the one a reason has by itself.
    static let silenceWord = "none"
    static let ownWord = "default"

    /// Reads the value of a setting: a path when it has a slash in it, the name of a
    /// system sound otherwise. `none`, in any letter case, is no sound.
    init?(_ value: String) {
        if value.lowercased() == Self.silenceWord {
            return nil
        }

        self = value.contains("/") ? .file(value) : .named(value)
    }
}
