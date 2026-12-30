//
//  NotificationShowing.swift
//  ZuttoEngine
//

/// What is shown of a notification that arrives while the app is in front.
public nonisolated enum NotificationShowing: Sendable {
    case banner

    /// For the message the person asked for, to see and hear that one arrives.
    case bannerWithSound
}
