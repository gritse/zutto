//
//  PushShowing.swift
//  Zutto
//

import Foundation

/// What a phone shows of a message that arrived: all that is decided about it, so that
/// whoever shows it, an extension that no test reaches into, only carries it out.
public nonisolated enum PushShowing: Equatable, Sendable {
    case notice(PushNotice)

    /// The harmless text the message came with stays: it does not open, is of a newer
    /// machine's making, or is too old. Without a sound when it was here before.
    case asItCame(hasSound: Bool)

    /// - Parameters:
    ///   - payload: What the notification came with (`userInfo`).
    ///   - shared: What the phone keeps, or `nil` when it was not handed out, as before the
    ///     phone was unlocked for the first time.
    ///   - seen: The messages it had lately.
    ///   - waiting: How many tabs need the person on each machine. Only a message that is
    ///     news changes it: neither one that comes again nor the harmless text says anything
    ///     new.
    ///   - now: Milliseconds since 1970, by the phone's clock.
    public static func of(_ payload: [AnyHashable: Any], with shared: PushShared?, seen: inout PushSeen, waiting: inout PushWaiting, now: Int) -> PushShowing {
        guard let envelope = PushEnvelope(payload),
              let shared,
              let machine = shared.machine(phone: envelope.phone),
              let keys = machine.keys,
              let content = try? PushContent(opening: envelope.body, with: keys)
        else {
            return .asItCame(hasSound: true)
        }

        switch seen.take(content, now: now) {
        case .news:
            let badge = waiting.take(content, from: machine.phone, now: now) ? waiting.sum(among: shared.machines.map(\.phone)) : nil

            return .notice(PushNotice(content, from: machine, hasSound: true, badge: badge))

        case .again: return .notice(PushNotice(content, from: machine, hasSound: false))
        case .tooOld(let wasSeen): return .asItCame(hasSound: !wasSeen)
        }
    }
}
