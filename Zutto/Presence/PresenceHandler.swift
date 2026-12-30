//
//  PresenceHandler.swift
//  Zutto
//

/// Looks now and then whether somebody is at this Mac, as `PresenceLooks` wants it, and at
/// once when the Mac or its screens wake, and tells the window. It looks only while there is
/// an agent to tell, and not while nobody is there and the screens are dark: whoever comes
/// back lights them up.
final class PresenceHandler {
    /// Receives what a look came to, as the action that tells the window.
    var onAction: (PresenceAction) -> Void = { _ in }

    private let presence: any UserPresence
    private var looks = PresenceLooks()

    /// What was told last.
    private var told: Bool?

    private var isWatching = false
    private var areScreensDark = false

    /// The wait for the next look.
    private var waiting: Task<Void, Never>?

    init(presence: any UserPresence) {
        self.presence = presence

        presence.onEvent = { [weak self] event in
            self?.take(event)
        }
    }

    deinit {
        waiting?.cancel()
    }

    func execute(_ effect: PresenceEffect) {
        switch effect {
        case .watch:
            guard !isWatching else {
                return
            }

            isWatching = true
            look()

        case .rest:
            isWatching = false
            waiting?.cancel()
            told = nil
            presence.isOnTime = false
        }
    }

    private func take(_ event: PresenceEvent) {
        switch event {
        case .willSleep:
            looks.leave(presence.read())

        case .woke:
            break

        case .screensSlept:
            areScreensDark = true

        case .screensWoke:
            areScreensDark = false
        }

        if isWatching {
            look()
        }
    }

    private func look() {
        waiting?.cancel()

        let finding = looks.take(presence.read())

        // Only while somebody is there: an agent believes it for two looks and a half, and a
        // look that comes later than that has a phone ring beside them.
        presence.isOnTime = finding.isSomebodyThere == true

        if finding.isSomebodyThere != false || !areScreensDark {
            waiting = Task { [weak self, presence] in
                guard (try? await presence.wait(for: finding.next)) != nil, !Task.isCancelled else {
                    return
                }

                self?.look()
            }
        }

        // That somebody is there is told each time, as an agent believes it for a while alone.
        if finding.isSomebodyThere == true || finding.isSomebodyThere != told {
            told = finding.isSomebodyThere
            onAction(.found(isSomebodyThere: finding.isSomebodyThere))
        }
    }
}
