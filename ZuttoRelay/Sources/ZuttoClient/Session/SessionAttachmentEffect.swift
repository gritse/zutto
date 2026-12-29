//
//  SessionAttachmentEffect.swift
//  Zutto
//

/// What a tab's attachment asks the app to do about the tab's session
/// (`SessionAttachment`). They come in the order they are to be done in.
public nonisolated enum SessionAttachmentEffect: Equatable, Sendable {
    /// Connect the tab to its session, which paints it a view.
    ///
    /// A tab that still has the connection of an earlier `attach`, which no `letGo`
    /// took, keeps that one, and nothing is done: there is never a second connection
    /// of the tab beside the first, which the session would take for another
    /// window's.
    ///
    /// - Parameter takingBack: Whether it takes the session from whatever window
    ///   shows it, at the person's word. Every other attach keeps another Zutto's
    ///   window, and is refused while one shows the session.
    case attach(takingBack: Bool)

    /// Let go of the tab's connection to its session and of what the tab shows of
    /// it. The session runs on where it is. From then on that connection reports
    /// nothing to the attachment: its end, told as `lost`, would be taken for the end
    /// of the connection the tab has by then. A wait that `attachLater` began is not
    /// ended by it.
    case letGo

    /// Take no more typing in the tab until its session is let go of, or until
    /// `takeTyping`: its
    /// connection is gone, or may be, and what is typed would be lost or reach the
    /// shell late.
    case refuseTyping

    /// Take typing in the tab again, which `refuseTyping` had stopped: its connection
    /// was there all along, and stays.
    case takeTyping

    /// Tell the attachment a moment from now that the wait is over
    /// (`SessionAttachment.attachDue`). A tab has one wait: a new one takes the
    /// place of one that is not over yet.
    case attachLater
}
