//
//  FakeSoundPlayer.swift
//  Hangar
//

/// Stands in for the system's sounds in previews and tests: it records what it was
/// asked to play and makes no sound.
final class FakeSoundPlayer: SoundPlaying {
    /// Every sound it was asked to play, in order.
    private(set) var played: [AttentionSound] = []

    /// The sounds that cannot be found. Asking for one of them fails.
    var missing: [AttentionSound] = []

    func play(_ sound: AttentionSound) throws(SoundError) {
        guard !missing.contains(sound) else {
            throw .notFound(sound)
        }

        played.append(sound)
    }
}
