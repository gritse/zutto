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
///
/// The signal is ignored before the stream is asked for, never after: on Linux,
/// setting what a signal does once a source watches it takes the watching away.
///
/// A source starts watching a moment after it was made, on a thread of the system's,
/// and a signal that is ignored and arrives before that is gone: seen on Linux, where
/// one sent right after the source was made never came out. So the stream is handed
/// out once every source watches.
public nonisolated enum SignalStream {
    /// The signals of these numbers, each time one arrives. It returns once all of
    /// them are watched: a signal that arrives after that comes out of the stream.
    ///
    /// The signals are watched until the stream ends: when the task that reads it is
    /// cancelled. A stream that is only dropped goes on watching, because what it is
    /// fed by holds it. A session process makes one, for as long as it runs.
    public static func of(_ signals: [Int32]) async -> AsyncStream<Int32> {
        let (stream, continuation) = AsyncStream.makeStream(of: Int32.self)
        let (watched, watching) = AsyncStream.makeStream(of: Void.self)

        let sources = signals.map { number in
            let source = DispatchSource.makeSignalSource(signal: number)

            source.setEventHandler {
                continuation.yield(number)
            }

            source.setRegistrationHandler {
                watching.yield()
            }

            source.activate()

            return source
        }

        // Each source says once that it watches.
        var watchedSoFar = 0

        if !sources.isEmpty {
            for await _ in watched {
                watchedSoFar += 1

                if watchedSoFar == sources.count {
                    break
                }
            }
        }

        // The end of the stream is the end of the watching.
        continuation.onTermination = { _ in
            for source in sources {
                source.cancel()
            }
        }

        return stream
    }
}
