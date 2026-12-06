//
//  LocalNetworkAsking.swift
//  Hangar
//

/// Has macOS ask the person, once, whether Hangar may reach devices on the local
/// network. The live one makes the system ask by looking for services there for a
/// moment (`BonjourLocalNetworkPrompt`). A test and the app that hosts the tests are
/// handed a fake.
///
/// Why Hangar asks itself: a program in a session reaches the local network with
/// Hangar's permission, and so does `ssh` to a machine there. macOS asks about that
/// only when an app looks for services, never when a program merely connects: an app
/// the person was never asked about is refused without a word
/// (`docs/server-research.md`, section 12.10).
protocol LocalNetworkAsking: AnyObject {
    /// Has the system ask, unless it was asked for before. It returns at once.
    func askOnce()
}
