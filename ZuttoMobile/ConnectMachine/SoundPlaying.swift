//
//  SoundPlaying.swift
//  Zutto
//

/// What plays a short sound. Each call can keep its caller waiting.
nonisolated protocol SoundPlaying: Sendable {
    /// Takes what playing needs. `false`: there is no sound to be had.
    func prepare() -> Bool

    func start() -> Bool
    func stop()
}
