//
//  AudioFilePlayer.swift
//  Zutto
//

import AVFoundation

/// The system's player for a file of the app's. It is silent with the ring switch off, and
/// leaves music that plays alone.
nonisolated struct AudioFilePlayer: SoundPlaying {
    private let player: AVAudioPlayer

    init?(file: URL) {
        try? AVAudioSession.sharedInstance().setCategory(.ambient)

        guard let player = try? AVAudioPlayer(contentsOf: file) else {
            return nil
        }

        self.player = player
    }

    func prepare() -> Bool {
        player.prepareToPlay()
    }

    func start() -> Bool {
        player.play()
    }

    func stop() {
        player.stop()
    }
}
