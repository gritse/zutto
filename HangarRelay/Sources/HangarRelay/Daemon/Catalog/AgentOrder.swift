//
//  AgentOrder.swift
//  Hangar
//

import Darwin
import Foundation

/// Which of two copies of Hangar Agent keeps the catalog when their daemons meet: the
/// higher build number (`CFBundleVersion`) first, and of two with the same number the
/// copy installed later, by its folder's birth (`<copies>/<build>`), which stays what it
/// is for the copy's life. The daemons on both sides of a hand-over and the app go by
/// the same order, so that a rebuild of the agent whose number was not raised takes the
/// catalog over all the same, and an older copy never takes it back.
///
/// The number is never made from the build: it is in the bundle's `Info.plist`, which
/// the code signature covers, so it would change the build at every build.
public nonisolated struct AgentOrder: Comparable, Hashable, Sendable, CustomStringConvertible {
    /// The agent's build number.
    public let number: Int

    /// When its copy was installed, in microseconds since 1970, or 0 when that is
    /// not known: an agent of an older version did not say.
    public let installed: Int

    public init(number: Int, installed: Int) {
        self.number = number
        self.installed = installed
    }

    /// The order a `hello`'s reply or a `retire` says, or `nil` when it has no
    /// number.
    public init?(number: Int?, installed: Int?) {
        guard let number else {
            return nil
        }

        self.init(number: number, installed: installed ?? 0)
    }

    public static func < (one: AgentOrder, other: AgentOrder) -> Bool {
        (one.number, one.installed) < (other.number, other.installed)
    }

    public var description: String {
        "\(number), installed \(installed)"
    }

    /// The order of the agent's bundle at a path, in a copy's folder or inside an
    /// app, or `nil` when its number cannot be read.
    public static func of(bundle: String) -> AgentOrder? {
        guard let number = number(ofBundle: bundle) else {
            return nil
        }

        let folder = (bundle as NSString).deletingLastPathComponent

        return AgentOrder(number: number, installed: installed(folder) ?? 0)
    }

    /// The build number in the `Info.plist` of the bundle at a path.
    public static func number(ofBundle bundle: String) -> Int? {
        let version = Bundle(path: bundle)?.object(forInfoDictionaryKey: kCFBundleVersionKey as String) as? String

        return version.flatMap { Int($0) }
    }

    /// When a folder was made, in microseconds since 1970, or `nil` when it is not
    /// there.
    public static func installed(_ folder: String) -> Int? {
        var status = stat()

        guard stat(folder, &status) == 0 else {
            return nil
        }

        let birth = status.st_birthtimespec

        return max(birth.tv_sec, 0) * 1_000_000 + max(birth.tv_nsec, 0) / 1000
    }
}
