//
//  SystemSoundPlayer.swift
//  Hangar
//

import AppKit

/// Plays sounds through the system: the ones that come with the app, the system's own
/// alert sounds by name, or a sound file.
final class SystemSoundPlayer: SoundPlaying {
    func play(_ sound: AttentionSound) throws(SoundError) {
        guard let loaded = load(sound) else {
            throw .notFound(sound)
        }

        // A system sound is one shared object, and it refuses to play while it is still
        // playing. It is stopped first, so that two tabs asking one after the other are
        // both heard: the sound starts over. A sound from a file is a new object every
        // time, so stopping it does nothing and two of them play over each other.
        loaded.stop()
        loaded.play()
    }

    /// The kind of file the app's own sounds are.
    static let bundledSoundExtension = "mp3"

    private func load(_ sound: AttentionSound) -> NSSound? {
        switch sound {
        case .bundled(let name):
            Bundle.main.url(forResource: name, withExtension: Self.bundledSoundExtension).flatMap {
                NSSound(contentsOf: $0, byReference: true)
            }

        case .named(let name):
            NSSound(named: name)

        case .file(let path):
            NSSound(contentsOfFile: (path as NSString).expandingTildeInPath, byReference: true)
        }
    }
}
