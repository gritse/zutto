//
//  MachineAddedSound.swift
//  Zutto
//

import Foundation

/// The chime of a machine that was added.
enum MachineAddedSound {
    /// The sound's file. It is named nowhere else.
    static let file = Bundle.main.url(forResource: "MachineAdded", withExtension: "caf")

    private static let sound = ShortSound { [file] in
        file.flatMap(AudioFilePlayer.init)
    }

    /// Returns at once, and is not heard at all when the phone's audio does not answer.
    static func play() {
        sound.play()
    }
}
