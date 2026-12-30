//
//  CatalogPresence.swift
//  Zutto
//

/// Whether somebody is at the Mac a Zutto runs on, as it tells every agent (`presence`), so
/// that no phone is told what the person can see there.
///
/// ```
/// {"idle":12,"seconds":150,"zutto":"9A0E…"}
/// ```
///
/// It is true for as long as it says and no longer: a Zutto that is gone, or whose Mac
/// sleeps, keeps nothing back for good.
public nonisolated struct CatalogPresence: Codable, Equatable, Sendable {
    /// This run of the Zutto that says it, a UUID, as its windows name it to a session
    /// (`WireHello.zutto`).
    public var zutto: String?

    /// For how long somebody counts as being there from now on, 0 to 600; 0 says that nobody
    /// is there any more.
    public var seconds: Int?

    /// How many seconds ago the last input at that Mac was, 0 to 600, and 0 when it is left
    /// out: what finished before it was seen there, and what finished after it perhaps not.
    public var idle: Int?

    public init(zutto: String? = nil, seconds: Int? = nil, idle: Int? = nil) {
        self.zutto = zutto
        self.seconds = seconds
        self.idle = idle
    }
}
