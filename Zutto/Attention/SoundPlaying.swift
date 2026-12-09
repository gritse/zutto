//
//  SoundPlaying.swift
//  Zutto
//

/// Plays the sounds that say a tab asks for attention.
protocol SoundPlaying {
    func play(_ sound: AttentionSound) throws(SoundError)
}
