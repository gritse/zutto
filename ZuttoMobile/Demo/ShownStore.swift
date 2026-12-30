//
//  ShownStore.swift
//  Zutto
//

import Observation
import SwiftUI
import ZuttoEngine
import ZuttoTerminal

/// What the app's screens are over: the person's own machines, or the demo while they try it.
///
/// The demo is a store beside the app's own, which goes on meanwhile, with its own pictures and its own
/// fields for a message. All of it is in memory, and gone once the person leaves: an app that was ended
/// begins with the person's own machines again.
@Observable
final class ShownStore {
    /// A store with what the app keeps beside it.
    struct Shown {
        let store: ZuttoStore
        let pictures: TerminalPictures
        let drafts: MessageDrafts
    }

    static let ofThisApp = ShownStore(own: Shown(store: .ofThisApp, pictures: .ofThisApp, drafts: .ofThisApp))

    private let own: Shown
    private var demo: Shown?

    init(own: Shown) {
        self.own = own
    }

    var shown: Shown {
        demo ?? own
    }

    func tryDemo() {
        guard demo == nil else {
            return
        }

        let store = ZuttoStore.demo()

        demo = Shown(store: store, pictures: TerminalPictures(folder: nil), drafts: MessageDrafts(store.messages))
    }

    /// The person tapped a notification. It is about a machine of their own: the demo is left
    /// for it.
    func tapped(notification payload: [AnyHashable: Any], from date: Date) {
        leaveDemo()
        own.store.tapped(notification: payload, from: date)
    }

    /// Hands on what the system tells of the person's own machines, whatever is shown.
    func took(notificationToken token: Data?) {
        own.store.took(notificationToken: token)
    }

    func arrived(notification payload: [AnyHashable: Any]) -> NotificationShowing {
        own.store.arrived(notification: payload)
    }

    /// The demo goes with all that was done in it.
    ///
    /// - Returns: What is done once no file of it is left: a photo may still be on its way from iCloud.
    @discardableResult
    func leaveDemo() -> Task<Void, Never>? {
        guard let left = demo else {
            return nil
        }

        demo = nil
        AttachmentMaker.removeCopies()
        left.store.removeFilesOfTheDemo()

        return Task {
            await left.drafts.stop()

            // What was being written as the person left.
            left.store.removeFilesOfTheDemo()
        }
    }
}
