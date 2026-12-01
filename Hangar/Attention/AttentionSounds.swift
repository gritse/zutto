//
//  AttentionSounds.swift
//  Hangar
//

import os

/// Makes a tab that started asking for attention heard, and keeps a tab that was just
/// heard quiet for a moment.
final class AttentionSounds {
    /// How long a tab that was just heard stays quiet. What a terminal prints decides when
    /// a tab asks, so output that asks over and over, such as a log printed again, must
    /// not turn into a stream of sounds.
    private static let quietTime = Duration.seconds(2)

    private let player: any SoundPlaying
    private let logger = Logger(subsystem: "com.secfolder.Hangar", category: "Sound")

    private var throttle = Throttle<WorkspaceTab.ID>(interval: quietTime)

    init(player: any SoundPlaying) {
        self.player = player
    }

    /// Plays the sound of a tab, unless the tab was heard a moment ago. A sound that
    /// cannot be found is named in the log, and nothing is heard.
    func play(_ sound: AttentionSound, for tab: WorkspaceTab.ID) {
        guard throttle.allows(tab) else {
            return
        }

        do {
            try player.play(sound)
        } catch {
            logger.error("\(error.message, privacy: .public)")
        }
    }

    /// Forgets a tab that closed, or the old id of one that moved to another workspace,
    /// so that nothing is kept about it.
    func forget(_ tab: WorkspaceTab.ID) {
        throttle.forget(tab)
    }
}
