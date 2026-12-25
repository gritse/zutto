//
//  LinkWire.swift
//  Zutto
//

internal import Network
internal import NIOCore
internal import NIOTransportServices

/// The system's own connection under a link, reached to end the link without anything
/// more of it being sent.
///
/// swift-nio-transport-services only ever ends the system's connection in order
/// (`NWConnection.cancel`): what the system took and has not sent, or sent and was
/// not told that it arrived, it goes on sending after that, and delivers once the
/// network is back, minutes later. `NWConnection.forceCancel` ends it at once: TCP
/// resets the connection and throws all of that away. The library has no call for
/// it; it hands out the system's connection as a channel's option
/// (`NIOTSChannelOptions.connection`), which is read here and nowhere else.
///
/// It has to come first: after a cancel in order a force cancel changes nothing,
/// and the system keeps the connection and sends what it holds (measured on macOS
/// 27.2). So a connection that was closed in order, or that the library ended
/// itself, cannot be given up afterwards.
enum LinkWire {
    /// Ends the connection without sending what is left of it, and closes the
    /// channel. Called on the connection's event loop: the system's connection goes
    /// first, so that nothing the closing writes leaves either, and the channel in
    /// the same turn, as the library takes the system's word that a connection was
    /// cancelled only for a channel that is closed.
    static func abort(_ channel: any Channel) {
        if let connection = try? channel.syncOptions?.getOption(NIOTSChannelOptions.connection) {
            connection.forceCancel()
        }

        channel.close(promise: nil)
    }
}
