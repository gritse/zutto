//
//  NotificationAsking.swift
//  ZuttoEngine
//

/// The system's notifications of this app, or ones a test plays.
protocol NotificationAsking: AnyObject {
    /// Whether the app may show any.
    func permission() async -> PushPermission

    /// Asks the person, unless they were asked before.
    func ask() async -> PushPermission

    /// Takes away every notification of the app that is still shown.
    func takeAllAway()

    /// Puts a number on the app's icon, or none with 0.
    func show(number: Int)
}
