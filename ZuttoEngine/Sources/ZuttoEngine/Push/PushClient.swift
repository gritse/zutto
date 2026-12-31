//
//  PushClient.swift
//  ZuttoEngine
//

internal import ZuttoProtocol

/// What this app says of itself to each machine's agent, which decides by it when a phone is
/// told: the facts as they are now, and what each agent heard last.
nonisolated struct PushClient: Equatable, Sendable {
    /// A state of a program that a phone can be told of, as it began.
    struct News: Hashable, Sendable {
        let session: String
        let record: String
        let state: String

        /// By the machine's clock; `nil` when no time is known.
        let began: Int?
    }

    /// What an agent was told on the connection there is.
    struct Said: Equatable, Sendable {
        /// Without what the app had heard by then. `nil` once it is to be said again though nothing
        /// changed.
        var client: CatalogClient?

        /// What the tab on the screen said of itself by then, which the person saw, and what the
        /// rules drop in any tab: an agent goes by either only when the app spoke after it began.
        var news: Set<News> = []

        /// Whether the agent does not know the word: it hears it no more on this connection.
        var isRefused = false
    }

    /// How often it is said while the app is in front, though nothing changed: an agent takes an
    /// iPhone that says nothing for a minute for one that is gone.
    static let step = Duration.seconds(20)

    /// How long a tab has to be on the screen before the person looked at it. A swipe through the
    /// tabs shows each for a blink, and what was seen is told to nobody any more.
    static let glance = Duration.seconds(1)

    /// Whether nothing is said to anybody, as by a made-up store, the demo's among them.
    var isSilent = false

    /// Whether the app is in front, and active: not under Control Centre, a call or the app
    /// switcher.
    var isInFront = false

    var said: [Machine.ID: Said] = [:]

    /// Numbers the waits before it is all said again: one that belongs to an earlier time in
    /// front means nothing.
    private(set) var wait = 0

    /// The tab that is on the screen, and whether it was for so long that the person looked at it.
    private(set) var onScreen: WorkspaceTab.ID?
    private(set) var hasLooked = false

    /// Numbers the glances: a wait for an earlier one means nothing.
    private(set) var glances = 0

    /// Follows which tab is on the screen, `nil` for none.
    mutating func show(_ tab: WorkspaceTab.ID?) -> [PushEffect] {
        guard tab != onScreen else {
            return []
        }

        onScreen = tab
        hasLooked = false
        glances += 1

        return tab == nil ? [] : [.waitForALook(glances, Self.glance)]
    }

    /// A glance is over: it was a look, if the same tab is still there.
    mutating func looked(after number: Int) {
        hasLooked = number == glances && onScreen != nil || hasLooked
    }

    /// The app is in front now.
    mutating func arrive() -> [PushEffect] {
        guard !isInFront else {
            return []
        }

        isInFront = true
        wait += 1

        return isSilent ? [] : [.waitToSpeak(wait, Self.step)]
    }

    /// A wait is over: everybody is to hear it again.
    mutating func speakAgain(after number: Int) -> [PushEffect] {
        guard isInFront, number == wait else {
            return []
        }

        for machine in said.keys {
            said[machine]?.client = nil
        }

        return [.waitToSpeak(wait, Self.step)]
    }
}
