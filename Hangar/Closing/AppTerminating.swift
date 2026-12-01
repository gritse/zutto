//
//  AppTerminating.swift
//  Hangar
//

/// Quits the app for the window, and takes the window's answer when the app asks
/// whether it may quit.
protocol AppTerminating: AnyObject {
    /// Asks the app to quit. The app asks back whether it may, which reaches the
    /// window's store as a request to quit.
    func quit()

    /// Tells the app, which is waiting for the person's answer to "Quit Hangar?",
    /// whether it quits.
    func answer(_ shouldQuit: Bool)
}
