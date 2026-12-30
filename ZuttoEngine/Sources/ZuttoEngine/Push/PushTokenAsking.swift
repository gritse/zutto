//
//  PushTokenAsking.swift
//  ZuttoEngine
//

internal import Foundation

/// Apple's word for this app on this phone, with which the server reaches it. It is asked
/// for in every run and kept nowhere, as Apple says.
protocol PushTokenAsking: AnyObject {
    /// Called with the token, also when Apple gives another one, and with `nil` when there is
    /// none now. Without a network nothing may be said at all.
    var onToken: (Data?) -> Void { get set }

    func askForToken()

    /// Gives it up: from then on the system shows nothing that is sent, whatever the server
    /// knows.
    func giveUpToken()
}
