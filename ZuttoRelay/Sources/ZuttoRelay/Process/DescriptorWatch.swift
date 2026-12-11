//
//  DescriptorWatch.swift
//  Zutto
//

import Foundation

/// Says when a file descriptor can be read, and when it can be written to, so that
/// nothing has to wait on it: the descriptor is set not to block, and read or written
/// where this says it can be.
///
/// It takes the descriptor over: `close()` closes it, and so does letting go of the
/// watch.
///
/// It is a dispatch source on the descriptor itself, which calls on one of the
/// system's queues: no queue of ours is made for it, as none is for a signal
/// (`SignalStream`). Not `FileHandle`'s `readabilityHandler` and
/// `writeabilityHandler`: Foundation watches a duplicate of the descriptor, made
/// without close-on-exec, on Linux (`FileHandle.swift` 142 at `swift-6.4.2-RELEASE`)
/// and on macOS (seen on macOS 27.2). A shell that is started while a handler is set
/// would get that duplicate, of the listening socket and of the window's connection,
/// and hold both for as long as it runs.
///
/// It is for pipes and sockets, which is all the session side watches. Linux
/// refuses to watch a device such as the null device, and Dispatch then never calls:
/// whoever may be handed one looks first (`SessionProcess.endedIfADevice`).
///
/// A handler is called again and again for as long as the descriptor can be read, or
/// written to, and it is set: at its end a descriptor counts as readable for good, so
/// whoever reads the end takes the handler away.
///
/// A descriptor must not be closed while a source still watches it. So `close()`
/// tells the sources to stop, and the descriptor is closed when the last of them has:
/// after any call of a handler that was under way, and not at once. Nothing here
/// needs it to be at once. Whoever closes a watch has stopped reading under a lock
/// of its own by then (`DescriptorTransport`). The sources and what closes the
/// descriptor are in `DescriptorWatch+Sources.swift`.
nonisolated final class DescriptorWatch: Sendable {
    private let sources: Sources

    /// - Parameter descriptor: The descriptor to watch, which is the watch's from
    ///   here on.
    init(_ descriptor: Int32) {
        sources = Sources(descriptor)
    }

    deinit {
        sources.close()
    }

    /// Has the handler called whenever the descriptor can be read, on any thread, or
    /// with `nil` no longer.
    func whenReadable(_ handler: (@Sendable () -> Void)?) {
        sources.watch(\.reading, with: handler)
    }

    /// Has the handler called whenever the descriptor can be written to, on any
    /// thread, or with `nil` no longer.
    func whenWritable(_ handler: (@Sendable () -> Void)?) {
        sources.watch(\.writing, with: handler)
    }

    /// Stops watching and closes the descriptor.
    func close() {
        sources.close()
    }
}
