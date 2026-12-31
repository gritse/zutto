//
//  CatalogOwnID.swift
//  Zutto
//

/// Every id below 1 that is taken on a connection to an agent. What a window asks for the
/// person counts up from 1 (`MachineCatalog.asked`); what an app asks for itself has
/// one of these, whose replies change nothing. They are named here, all of them, so that
/// no two askers take the same: a reply taken for another's leaves its own request
/// waiting, and a request that waits too long has a good connection given up.
public nonisolated enum CatalogOwnID {
    /// What a window tells an agent of who is at its Mac (`presence`), again and again. The
    /// app's, as its settings are. An agent before 0.1.12 refuses it, which is no fault.
    public static let presence = 0

    /// What an app tells an agent of itself (`client`), in place of `presence`: an app says
    /// one of the two.
    public static let client = 0

    /// The heartbeat's `ping` (`CatalogHandler`).
    static let ping = -1

    /// The settings a window tells an agent. The app's, which its handler has no part in:
    /// it is sent, waited for and answered as any request of the window's.
    public static let settings = -2

    /// The last `client` of an app that quits, which waits for its answer: it says that the
    /// word arrived.
    public static let lastClient = -3

    /// What a phone asks an agent of the messages it is to be sent (`push_subscribe`,
    /// `push_unsubscribe`, `push_test`). The app's for iOS, whose reducer takes the replies
    /// before anybody else sees them; each is sent once at a time.
    public static let pushSubscribe = -4
    public static let pushUnsubscribe = -5
    public static let pushTest = -6

    /// Whether an id is one of a phone's about its messages.
    public static func isAboutPush(_ id: Int) -> Bool {
        [pushSubscribe, pushUnsubscribe, pushTest].contains(id)
    }

    /// The lines of what an agent decided about messages (`push_log`), which the app for iOS
    /// asks for.
    public static let pushLog = -7

    /// The `ping` of the first look at a connection after a sleep
    /// (`CatalogHandler.beginCheck`). Each later look of the same handler takes the next
    /// one down, so everything from here down is the looks', and nobody else's. It leaves
    /// room above it: -8 to -99 are for others that are named here.
    static let firstCheck = -100
}
