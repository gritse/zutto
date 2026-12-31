//
//  NotificationRules.swift
//  ZuttoEngine
//

/// When this phone is told of what happens on the machines: what each machine's Zutto goes by. It alone knows who sits at a
/// Mac and what is on which screen. Times are in seconds.
public nonisolated struct NotificationRules: Equatable, Sendable {
    /// What an app that somebody uses does to a notification.
    public enum Meanwhile: Sendable, CaseIterable {
        /// It waits until nobody is there any more.
        case waits

        /// It waits while its tab is on that screen, and is shown at once otherwise.
        case waitsOnScreen

        /// It is shown all the same.
        case tells

        /// It is never shown.
        case never
    }

    /// What says that the person saw it there, so that they are not told any more.
    public enum Seen: Sendable, CaseIterable {
        case never

        /// They typed or moved the mouse after it happened, in any app of that Mac.
        case byInput

        /// Its tab was on the screen.
        case onScreen

        /// Both.
        case byInputOnScreen
    }

    /// When somebody counts as being at a Mac whose Zutto is connected to the machine.
    public struct AtMac: Equatable, Sendable {
        /// For how long after the last input; `nil`: for as long as Zutto is open there.
        public var idle: Int?

        /// Only while Zutto is in front there.
        public var onlyInFront: Bool

        public init(idle: Int?, onlyInFront: Bool = false) {
            self.idle = idle
            self.onlyInFront = onlyInFront
        }
    }

    /// The rules for one of the things that happen.
    public struct Event: Equatable, Sendable {
        /// How long it has to last.
        public var wait: Int

        /// While somebody is at a Mac, and while this app is in front on a phone.
        public var atMac: Meanwhile
        public var onPhone: Meanwhile

        public var seenAtMac: Seen
        public var seenOnPhone: Seen

        /// When somebody counts as being at a Mac for this one alone; `nil`: as for the others.
        public var ownAtMac: AtMac?

        /// After how long it is shown though somebody is there; `nil`: it is not.
        public var longest: Int?
    }

    public var needsYou: Event
    public var failed: Event
    public var finished: Event

    public var atMac: AtMac

    /// How long after they left, or after nobody was there any more, it is shown: somebody who is back by then is not told.
    public var settle: Int

    /// Whether they are the ones a phone has unless somebody changed them.
    public var areUsual: Bool {
        self == .usual
    }
}
