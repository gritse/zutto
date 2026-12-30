//
//  NotificationShowing.swift
//  ZuttoEngine
//

/// What is shown of a notification that arrives while the app is in front.
public nonisolated enum NotificationShowing: Sendable {
    /// The person looks at the tab it is about.
    case nothing

    case banner

    /// For the message the person asked for, to see and hear that one arrives.
    case bannerWithSound
}
