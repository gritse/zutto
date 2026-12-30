//
//  PushTokenAsking.swift
//  ZuttoEngine
//

/// Apple's word for this app on this phone, with which the server reaches it: the phone's own
/// is UIKit's, which the terminal's target hands in; a test plays one. It is asked for in every
/// run and kept nowhere, as Apple says. The answer comes to the app's delegate, which hands it
/// to the store (`ZuttoStore.took(notificationToken:)`); without a network none comes at all.
package protocol PushTokenAsking: AnyObject {
    func askForToken()

    /// Gives it up: from then on the system shows nothing that is sent, whatever the server
    /// knows.
    func giveUpToken()
}
