//
//  OpenTab.swift
//  Zutto
//

/// The tab that was shown when the app ended, which the next run opens again.
enum OpenTab {
    /// What it is kept under with the scene, as its id; a list that is shown is no text. An
    /// optional would not do: the system keeps the value before when it is set `nil`, and the tab
    /// would be back after the person left it. A UI test that starts the app again has a key of its
    /// own, or it would find the tab of the test before.
    static let key: String = {
        #if DEBUG
        if let nameToKeepUnder {
            return "openTab " + nameToKeepUnder
        }
        #endif

        return "openTab"
    }()
}
