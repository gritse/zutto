//
//  TabEffect.swift
//  ZuttoEngine
//

/// The side effects of the open tab, which `TabHandler` carries out.
nonisolated enum TabEffect: Equatable, Sendable {
    /// Make a client and an asker for this attach, and a fresh view in the size of
    /// the surface, which the session paints.
    case attach(TabAttach)

    /// Let go of this attach's connection: its session is told `close`, and what it
    /// reports from now on is dropped. A view of it that is on screen stays, as the
    /// last picture, and takes nothing typed.
    case letGo(attach: Int)

    /// The view this attach painted is the picture from now on: put it into the
    /// surface, in place of whatever the surface shows. Without a surface, as none
    /// is in sight in this turn, it waits for one (`move`).
    case place(attach: Int, surface: Int?)

    /// Move the picture on screen to another surface.
    case move(toSurface: Int)

    /// Take the picture off the screen.
    case dropPicture

    /// Which attach takes what is typed from now on: none while the tab is not
    /// attached, the app is away or the machine's link is in doubt.
    case takeInput(attach: Int?)

    /// Tell a moment from now that the wait is over (`TabAction.attachDue`).
    case attachLater(WorkspaceTab.ID)

    /// Tell when this attach has taken long (`TabAction.slow`).
    case slowLater(attach: Int)

    /// Tell a turn later that the last surface went (`TabAction.putAwayDue`).
    case putAwaySoon
}

/// One attach of the open tab.
nonisolated struct TabAttach: Equatable, Sendable {
    /// Its number, by which what it reports is told from an earlier one's.
    let number: Int

    let tab: WorkspaceTab.ID

    /// The session's socket on its machine, or `nil` when the agent told none.
    let socket: String?

    let system: MachineSystem

    /// What this run of the app is called to the sessions.
    let zutto: String

    /// Whether the session is taken from another Zutto's window: only at the
    /// person's word.
    let takingBack: Bool

    /// The surface the fresh view is made for.
    let surface: Int
}
