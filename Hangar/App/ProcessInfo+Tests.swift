//
//  ProcessInfo+Tests.swift
//  Hangar
//

import Foundation

nonisolated extension ProcessInfo {
    /// Whether the app was launched to host the unit tests, not to be used. Xcode sets
    /// this variable in the app it runs tests in.
    var isRunningTests: Bool {
        environment["XCTestConfigurationFilePath"] != nil
    }
}
