//
//  PushHost.swift
//  ZuttoEngine
//

internal import Foundation

/// Where the server is that passes messages on.
nonisolated enum PushHost {
    static let root = URL(string: "https://push.zutto.sh")!

    /// Where a machine's agent hands it messages, which every agent is told and keeps: for
    /// good.
    static let messages = root.appending(path: "v1/push")
}
