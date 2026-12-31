//
//  PresenceHandler.swift
//  Zutto
//

import ZuttoClient

/// Looks every few seconds when the last input at this Mac was, and at once when the Mac or its
/// screens sleep or wake, or when the window asks, and tells the window when there may be
/// something for the agents (`PresenceLooks`). It looks only while there is an agent to tell, and
/// not while nobody touches the Mac and the screens are dark: whoever comes back lights them up.
final class PresenceHandler {
    /// How long quitting waits for the agents at most: many times what a machine far away takes
    /// to answer, and no longer than a person takes for at once.
    static let goodbyeLimit = Duration.milliseconds(500)

    /// Receives what a look came to, as the action that tells the window.
    var onAction: (PresenceAction) -> Void = { _ in }

    private let presence: any UserPresence
    private let timing: any RetryTiming
    private var looks = PresenceLooks()
    private var isWatching = false
    private var isLeaving = false
    private var areScreensDark = false

    /// The wait for the next look, and the one for a look the window asked for.
    private var waiting: Task<Void, Never>?
    private var asked: Task<Void, Never>?

    /// - Parameter timing: What a goodbye, and a look the window asked for, is waited for on,
    ///   which is no matter of a second more or less, as another look is.
    init(presence: any UserPresence, timing: any RetryTiming) {
        self.presence = presence
        self.timing = timing

        presence.onEvent = { [weak self] event in
            self?.take(event)
        }
    }

    deinit {
        waiting?.cancel()
        asked?.cancel()
    }

    func execute(_ effect: PresenceEffect) {
        switch effect {
        case .watch:
            guard !isLeaving else {
                return
            }

            isWatching = true
            looks.tellAgain()
            look(isAsked: true)

        case .rest:
            stop()

        case .look(let time):
            guard isWatching else {
                return
            }

            guard time > .zero else {
                look(isAsked: true)

                return
            }

            asked?.cancel()
            asked = Task { [weak self, timing] in
                guard (try? await timing.sleep(for: time)) != nil, !Task.isCancelled else {
                    return
                }

                self?.look(isAsked: true)
            }

        case .timeMarks:
            onAction(.marksCame(at: presence.read().awake))

        case .leave:
            leave()
        }
    }

    private func stop() {
        isWatching = false
        waiting?.cancel()
        asked?.cancel()
        presence.isOnTime = false
    }

    /// Looks a last time, for when the last input was: the one that quits the app, mostly.
    private func leave() {
        isLeaving = true
        stop()
        onAction(.leaving(looks.take(presence.read(), areScreensDark: areScreensDark)))

        waiting = Task { [weak self, timing] in
            guard (try? await timing.sleep(for: Self.goodbyeLimit)) != nil, !Task.isCancelled else {
                return
            }

            self?.onAction(.goodbyeOver)
        }
    }

    private func take(_ event: PresenceEvent) {
        switch event {
        case .willSleep:
            let look = looks.leave(presence.read(), areScreensDark: areScreensDark)

            if isWatching {
                onAction(.fallingAsleep(look))
            }

            return

        case .woke:
            looks.wake()

        case .screensSlept:
            areScreensDark = true

        case .screensWoke:
            areScreensDark = false
        }

        if isWatching {
            look(isAsked: true)
        }
    }

    /// - Parameter isAsked: Whether the window hears of it whatever it came to, as something
    ///   else than the last input changed.
    private func look(isAsked: Bool = false) {
        waiting?.cancel()

        let look = looks.take(presence.read(), areScreensDark: areScreensDark)

        // An agent believes an app for a while alone: a look that comes later than that has a
        // phone ring beside somebody who types.
        presence.isOnTime = PresenceLooks.areOnTime(after: look)

        if PresenceLooks.goOn(after: look) {
            waiting = Task { [weak self, presence] in
                guard (try? await presence.wait(for: PresenceLooks.step)) != nil, !Task.isCancelled else {
                    return
                }

                self?.look()
            }
        }

        if isAsked || look.isForAll {
            onAction(.looked(look))
        }
    }
}
