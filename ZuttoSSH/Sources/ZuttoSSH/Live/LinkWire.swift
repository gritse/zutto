//
//  LinkWire.swift
//  Zutto
//

internal import Dispatch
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
    /// channel. Called on the connection's event loop. The system's connection goes
    /// first, as the channel's own close would end it in order, and the channel in
    /// the same turn, as the library takes the system's word that a connection was
    /// cancelled only for a channel that is closed.
    ///
    /// - Returns: The system's connection, for whoever waits until it is over.
    @discardableResult
    static func abort(_ channel: any Channel) -> NWConnection? {
        let connection = connection(of: channel)

        connection?.forceCancel()
        channel.close(promise: nil)

        return connection
    }

    /// The system's connection of a channel that is open, read on the connection's
    /// event loop. The system says by its state when it is done with it
    /// (`cancelled`), which it is a moment after it was told to reset it.
    static func connection(of channel: any Channel) -> NWConnection? {
        try? channel.syncOptions?.getOption(NIOTSChannelOptions.connection)
    }

    /// Ends the connection as `abort` does, from any thread but the connection's
    /// own, and returns once the system says that it is done with the connection, or
    /// when the limit is over. It holds the thread that calls it that long: for an
    /// app that is about to be halted, which would otherwise be halted with the
    /// reset still to make.
    static func abortAndWait(_ channel: any Channel, within limit: DispatchTimeInterval) {
        let end = DispatchTime.now() + limit
        let asked = Asked()

        channel.eventLoop.execute {
            asked.connection = abort(channel)
            asked.done.signal()
        }

        guard asked.done.wait(timeout: end) == .success, let connection = asked.connection else {
            return
        }

        // The system resets the connection on a queue of its own, and says by the
        // connection's state when that is done. Nothing signals again, so each wait
        // is only a pause.
        while connection.state != .cancelled, DispatchTime.now() < end {
            _ = asked.done.wait(timeout: .now() + .microseconds(500))
        }
    }

    /// What the connection's event loop hands back to the thread that waits for it:
    /// written before the signal, and read after it.
    private final class Asked: @unchecked Sendable {
        let done = DispatchSemaphore(value: 0)
        var connection: NWConnection?
    }
}
