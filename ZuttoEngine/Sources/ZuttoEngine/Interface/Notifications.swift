//
//  Notifications.swift
//  ZuttoEngine
//

/// What the screen about notifications shows: whether the machines tell this phone when a tab needs the person, also
/// while the app is closed, and where that stands with each.
public nonisolated struct Notifications: Equatable, Sendable {
    /// Whether the person turned them on. It stays on when the system does not let them through: `problem` says so.
    public var isOn = false

    /// Whether the person is told as well when a program failed, and when one finished.
    public var tellsFailed = false
    public var tellsFinished = false

    /// What keeps them from coming, the one that counts first; `nil` when nothing does.
    public var problem: Problem?

    /// Each machine in the list, in its order; none while they are off, or the person does not let the app show any.
    public var machines: [NotifyingMachine] = []

    /// When this phone is told (`ZuttoStore.setNotificationRules(_:)`).
    public var rules = NotificationRules.usual

    /// Whether somebody changed them, also in something that `rules` cannot say, as another version
    /// of the app may have: `setNotificationRules(.usual)` takes that back, too.
    public var hasOwnRules = false

    /// What the machines wrote down of why phones were told, of each that was asked
    /// (`ZuttoStore.loadNotificationLog(from:)`).
    public var logs: [Machine.ID: NotificationLog] = [:]

    /// Whether they can be turned on or off: not in the demo.
    public var canChange = true

    public init() {}

    /// What keeps notifications from coming.
    public enum Problem: Sendable, CaseIterable {
        /// The person does not let the app show any, which only they change, in the system's Settings.
        case denied

        case offline

        /// Apple gives the app no way to be reached. The engine goes on trying by itself.
        case appleSilent

        /// Zutto's push server does not answer. The engine goes on trying by itself.
        case serverSilent

        /// The server does not take what this app says, or a newer version of it was here: it needs an update.
        case appTooOld

        /// This phone did not keep what the person wants, or the keys for it, as when it is full. Tried again when the
        /// app is back.
        case notKept

        /// This is the demo, whose machines send nothing.
        case demo
    }
}
