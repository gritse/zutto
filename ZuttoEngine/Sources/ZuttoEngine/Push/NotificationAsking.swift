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

    /// Takes the one of this name away, if there is one.
    func takeAway(_ name: String)

    /// Puts a number on the app's icon, or none with 0.
    func show(number: Int)
}
