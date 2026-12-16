//
//  AgentOrder+Bundle.swift
//  Zutto
//

import Darwin
import Foundation

// Where a copy of Zutto Agent on a Mac stands in the order: its bundle's build number,
// and when its folder was made.

public nonisolated extension AgentOrder {
    /// The order of the agent's bundle at a path, in a copy's folder or inside an
    /// app, or `nil` when its number cannot be read.
    static func of(bundle: String) -> AgentOrder? {
        guard let number = number(ofBundle: bundle) else {
            return nil
        }

        let folder = (bundle as NSString).deletingLastPathComponent

        return AgentOrder(number: number, installed: installed(folder) ?? 0)
    }

    /// The build number in the `Info.plist` of the bundle at a path.
    static func number(ofBundle bundle: String) -> Int? {
        let version = Bundle(path: bundle)?.object(forInfoDictionaryKey: kCFBundleVersionKey as String) as? String

        return version.flatMap { Int($0) }
    }

    /// When a folder was made, in microseconds since 1970, or `nil` when it is not
    /// there.
    static func installed(_ folder: String) -> Int? {
        var status = stat()

        guard stat(folder, &status) == 0 else {
            return nil
        }

        let birth = status.st_birthtimespec

        return max(birth.tv_sec, 0) * 1_000_000 + max(birth.tv_nsec, 0) / 1000
    }
}
