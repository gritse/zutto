//
//  WorkspaceTab+Attachment.swift
//  Zutto
//

nonisolated extension WorkspaceTab {
    /// What the tab's attachment asks for, as effects of the tabs, in its order. An
    /// attach that takes the session back says so before its connection.
    func effects(of asked: [SessionAttachmentEffect], on place: SessionPlace?) -> [TabsEffect] {
        var effects: [TabsEffect] = []

        for effect in asked {
            switch effect {
            case .attach(let takingBack):
                guard let session = relay?.session, let place else {
                    continue
                }

                if takingBack {
                    effects.append(.takeBack(id))
                }

                effects.append(.rejoinSession(id, session, on: place))

            case .letGo:
                effects.append(.letGoOfSession(id))

            case .refuseTyping:
                effects.append(.refuseTyping(id))

            case .takeTyping:
                effects.append(.takeTyping(id))

            case .attachLater:
                effects.append(.reattachLater(id))
            }
        }

        return effects
    }
}
