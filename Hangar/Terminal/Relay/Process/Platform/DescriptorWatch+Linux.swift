//
//  DescriptorWatch+Linux.swift
//  Hangar
//

#if os(Linux)

import Dispatch
import Foundation
import Synchronization

/// Says when a file descriptor can be read, and when it can be written to, so that
/// nothing has to wait on it: the descriptor is set not to block, and read or written
/// where this says it can be.
///
/// It takes the descriptor over: `close()` closes it, and so does letting go of the
/// watch.
///
/// On Linux this is a dispatch source on the descriptor itself, which calls on one of
/// the system's queues: no queue of ours is made for it, as none is for a signal
/// (`SignalStream`). Not `FileHandle`, as on macOS: Foundation on Linux watches a
/// duplicate of the descriptor, made without close-on-exec (`FileHandle.swift` 142 at
/// `swift-6.4.2-RELEASE`). A shell that is started while a handler is set would get
/// that duplicate, of the listening socket and of the window's connection, and hold
/// both for as long as it runs.
///
/// A handler is called again and again for as long as the descriptor can be read, or
/// written to, and it is set: at its end a descriptor counts as readable for good, so
/// whoever reads the end takes the handler away.
///
/// A descriptor must not be closed while a source still watches it. So `close()`
/// tells the sources to stop, and the descriptor is closed when the last of them has:
/// after any call of a handler that was under way, and not at once. Nothing here
/// needs it to be at once. Whoever closes a watch has stopped reading under a lock
/// of its own by then (`DescriptorTransport`).
nonisolated final class DescriptorWatch: Sendable {
    /// The sources on the descriptor, and what closes it. It is apart from the
    /// watch because a source holds it until that source has stopped, which is
    /// later than the watch may be let go of.
    private final class Sources: Sendable {
        struct State {
            var reading: (any DispatchSourceProtocol)?
            var writing: (any DispatchSourceProtocol)?

            /// How many sources were told to stop and have not said that they did.
            var stopping = 0

            var isClosed = false
        }

        let descriptor: Int32
        let state = Mutex(State())

        init(_ descriptor: Int32) {
            self.descriptor = descriptor
        }

        /// Replaces the source of one direction with one that calls the handler,
        /// or with none.
        func watch(_ direction: WritableKeyPath<State, (any DispatchSourceProtocol)?>, with handler: (@Sendable () -> Void)?) {
            state.withLock { state in
                if let old = state[keyPath: direction] {
                    state.stopping += 1
                    state[keyPath: direction] = nil

                    old.cancel()
                }

                guard let handler, !state.isClosed else {
                    return
                }

                let source: any DispatchSourceProtocol = direction == \State.reading
                    ? DispatchSource.makeReadSource(fileDescriptor: descriptor)
                    : DispatchSource.makeWriteSource(fileDescriptor: descriptor)

                source.setEventHandler(handler: handler)

                source.setCancelHandler { [self] in
                    stopped()
                }

                source.activate()

                state[keyPath: direction] = source
            }
        }

        /// Stops both sources, and closes the descriptor once they have stopped:
        /// here, when none was watching.
        func close() {
            let isFree = state.withLock { state -> Bool in
                guard !state.isClosed else {
                    return false
                }

                state.isClosed = true

                for direction in [\State.reading, \State.writing] {
                    guard let source = state[keyPath: direction] else {
                        continue
                    }

                    state.stopping += 1
                    state[keyPath: direction] = nil

                    source.cancel()
                }

                return state.stopping == 0
            }

            if isFree {
                Platform.close(descriptor)
            }
        }

        /// A source has stopped. The last one of a watch that was closed closes the
        /// descriptor.
        private func stopped() {
            let isFree = state.withLock { state -> Bool in
                state.stopping -= 1

                return state.isClosed && state.stopping == 0
            }

            if isFree {
                Platform.close(descriptor)
            }
        }
    }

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

#endif
