//
//  Config+InAppView.swift
//  HangarTests
//

@testable import Hangar

// The settings of the old in-app view, for the tests of that view: this Mac's tabs run
// their shells in the app, which background sessions, on without a config, would put in
// sessions of Hangar Agent instead.

extension Config {
    /// `background-sessions = false`, and nothing else.
    static let inAppView = Config(values: ["background-sessions": ["false"]])

    /// These settings, and `background-sessions = false` unless they say otherwise.
    static func inAppView(_ values: [String: [String]]) -> Config {
        Config(values: values.merging(["background-sessions": ["false"]]) { given, _ in given })
    }
}
