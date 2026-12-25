//
//  Workspace+Attachment.swift
//  Zutto
//

// A tab's attachment in the window: the rules are the attachment's own
// (`SessionAttachment`), and the window tells it what happened and carries out what
// it asks for as effects of the tabs.

nonisolated extension Workspace {
    /// Tells the attachment of one tab what happened, and hands back what it asks
    /// for as effects of the tabs. A tab that is not on the relay is told nothing.
    ///
    /// - Parameter place: Where the tab's session is found when it attaches, or `nil`
    ///   when its machine is not in use, as when what happened starts no attach.
    mutating func tellAttachment(
        ofTabAt index: Int,
        on place: SessionPlace?,
        _ happened: (inout SessionAttachment) -> [SessionAttachmentEffect]
    ) -> [TabsEffect] {
        guard var relay = tabs[index].relay else {
            return []
        }

        let asked = happened(&relay.attachment)

        tabs[index].relay = relay

        return tabs[index].effects(of: asked, on: place)
    }
}
