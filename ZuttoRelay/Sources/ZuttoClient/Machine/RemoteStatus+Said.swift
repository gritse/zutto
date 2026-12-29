//
//  RemoteStatus+Said.swift
//  Zutto
//

import Foundation

nonisolated extension RemoteStatus {
    /// Whether `ssh` said the machine refused one more session on the shared connection.
    public static func isSessionRefused(_ said: String) -> Bool {
        said.contains("Session open refused by peer")
    }

    /// Whether `ssh` said there is no route to the machine: on a Mac, what a refused
    /// Local Network access looks like too.
    public static func saysNoRoute(_ said: String) -> Bool {
        said.contains("No route to host")
    }
}
