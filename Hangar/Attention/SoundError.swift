//
//  SoundError.swift
//  Hangar
//

/// What can go wrong with playing a sound.
nonisolated enum SoundError: Error, Equatable {
    /// There is no sound of that name, or no sound file at that path.
    case notFound(AttentionSound)

    /// The failure in words, for the log.
    var message: String {
        switch self {
        case .notFound(.bundled(let name)): "The sound \(name) is missing from the app."
        case .notFound(.named(let name)): "There is no system sound called \(name)."
        case .notFound(.file(let path)): "The sound file \(path) could not be read."
        }
    }
}
