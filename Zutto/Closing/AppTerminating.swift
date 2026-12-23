//
//  AppTerminating.swift
//  Zutto
//

/// Quits the app for the window, takes the window's answer when the app asks whether it
/// may quit, and closes a window of the app that is not ours.
protocol AppTerminating: AnyObject {
    /// Asks the app to quit. The app asks back whether it may, which reaches the
    /// window's store as a request to quit.
    func quit()

    /// Tells the app, which asked whether it may quit, whether it does. Every such
    /// question gets one answer: at once when nothing is running, and after the person
    /// answered "Quit Zutto?" otherwise.
    func answer(_ shouldQuit: Bool)

    /// Closes the window that has the keyboard, as its close button does, when it is
    /// neither Zutto's own nor the settings.
    func closeOtherWindow()
}
