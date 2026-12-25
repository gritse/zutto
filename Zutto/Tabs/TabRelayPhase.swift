//
//  TabRelayPhase.swift
//  Zutto
//

/// Where a tab on the relay is with its session and its terminal view: the phase of
/// its attachment, under the name the window has for it.
///
/// What the window adds to it: a tab that comes back from the last launch with a
/// session that may still run is `rejoining`, and one whose session is gone then is
/// given a new one, which the reducer decides; `detached` is a tab the person took
/// the view off; and a tab that is `lost` says so in a terminal view.
typealias TabRelayPhase = SessionAttachmentPhase

nonisolated extension SessionAttachmentPhase {
    /// Whether the tab has a terminal view, or is about to be given one to say in
    /// why its session is gone.
    var hasView: Bool {
        switch self {
        case .attached, .lost: true
        case .reconnecting(let hasView): hasView
        case .unattached, .rejoining, .detached: false
        }
    }

    /// Whether the tab's session can be asked for a fresh view, or to give its view
    /// up: it is there, and the tab is connected to it.
    var isConnected: Bool {
        switch self {
        case .attached, .detached: true
        case .unattached, .rejoining, .reconnecting, .lost: false
        }
    }
}
