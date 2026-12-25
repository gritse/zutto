//
//  BackgroundTiming.swift
//  ZuttoEngine
//

/// The time the system gives an app that was left, to finish what it does. The
/// phone's own is UIKit's, which the terminal's target hands in; a test plays one
/// (`FakeBackgroundTime`).
package protocol BackgroundTiming: AnyObject {
    /// Asks for time. While time is held it does nothing: it knows whether it is, and
    /// nobody keeps that beside it.
    ///
    /// - Parameter whenItEnds: Called on the main actor when the system says that the
    ///   time runs out: whoever asked ends at once, and calls `end()`.
    func begin(whenItEnds: @escaping () -> Void)

    /// Gives the time back. Without time held it does nothing.
    func end()
}
