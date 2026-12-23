//
//  AgentOrder.swift
//  Zutto
//

/// Which of two copies of Zutto Agent keeps the catalog when their daemons meet: the
/// higher build number (`CFBundleVersion`) first, and of two with the same number the
/// copy installed later, by its folder's birth (`<copies>/<build>`), which stays what it
/// is for the copy's life. The daemons on both sides of a hand-over and the app go by
/// the same order, so that a rebuild of the agent whose number was not raised takes the
/// catalog over all the same, and an older copy never takes it back.
///
/// The number is never made from the build: it is in the bundle's `Info.plist`, which
/// the code signature covers, so it would change the build at every build. A bundle's
/// order is read on a Mac (`AgentOrder+Bundle.swift`).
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
}
