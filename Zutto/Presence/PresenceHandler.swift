//
//  PresenceHandler.swift
//  Zutto
//

/// Looks now and then whether somebody is at this Mac, as `PresenceLooks` wants it, and at
/// once when the Mac wakes, and tells the window.
final class PresenceHandler {
    /// Receives what a look came to, as the action that tells the window.
    var onAction: (PresenceAction) -> Void = { _ in }

    private let presence: any UserPresence
    private var looks = PresenceLooks()

    /// What was told last.
    private var told: Bool?

    /// The wait for the next look, once it is looked at at all.
    private var waiting: Task<Void, Never>?

    init(presence: any UserPresence) {
        self.presence = presence
    }

    deinit {
        waiting?.cancel()
    }

    func execute(_ effect: PresenceEffect) {
        switch effect {
        case .watch:
            guard waiting == nil else {
                return
            }

            presence.onWake = { [weak self] in
                self?.look()
            }

            look()
        }
    }

    private func look() {
        waiting?.cancel()

        let finding = looks.take(presence.read())

        waiting = Task { [weak self, presence] in
            guard (try? await presence.wait(for: finding.next)) != nil, !Task.isCancelled else {
                return
            }

            self?.look()
        }

        // That somebody is there is told each time, as an agent believes it for a while alone.
        if finding.isSomebodyThere == true || finding.isSomebodyThere != told {
            told = finding.isSomebodyThere
            onAction(.found(isSomebodyThere: finding.isSomebodyThere))
        }
    }
}
