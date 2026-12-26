//
//  MachineAddedSound.swift
//  Zutto
//

import AVFoundation

/// The chime of a machine that was added. It is silent with the ring switch off, and
/// leaves music that plays alone.
enum MachineAddedSound {
    private static let player: AVAudioPlayer? = {
        guard let file = Bundle.main.url(forResource: "MachineAdded", withExtension: "caf") else {
            return nil
        }

        return try? AVAudioPlayer(contentsOf: file)
    }()

    static func play() {
        try? AVAudioSession.sharedInstance().setCategory(.ambient)

        player?.currentTime = 0
        player?.play()
    }
}
