//
//  SignalStream.swift
//  Hangar
//

import Dispatch

/// Unix signals as a stream of their numbers.
///
/// A signal handler may do next to nothing: it runs in the middle of whatever the
/// process was doing. So signals are taken through dispatch sources, which is the one
/// use of Dispatch here, wrapped so that what comes out is a stream like any other. No
/// queue of ours is made for it: the sources call on the system's.
///
/// A dispatch source only watches a signal. What the signal does to the process
/// otherwise is still up to whoever asks for the stream: one that is to end nothing
/// by itself is ignored first, with `signal(_:SIG_IGN)`.
nonisolated enum SignalStream {
    /// The signals of these numbers, each time one arrives, until nobody reads the
    /// stream any more.
    static func of(_ signals: [Int32]) -> AsyncStream<Int32> {
        let (stream, continuation) = AsyncStream.makeStream(of: Int32.self)

        let sources = signals.map { number in
            let source = DispatchSource.makeSignalSource(signal: number)

            source.setEventHandler {
                continuation.yield(number)
            }

            source.activate()

            return source
        }

        // The stream keeps the sources for as long as somebody reads it.
        continuation.onTermination = { _ in
            for source in sources {
                source.cancel()
            }
        }

        return stream
    }
}
