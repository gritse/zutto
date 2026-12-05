//
//  DescriptorWatch+Darwin.swift
//  Hangar
//

#if canImport(Darwin)

import Foundation

/// Says when a file descriptor can be read, and when it can be written to, so that
/// nothing has to wait on it: the descriptor is set not to block, and read or written
/// where this says it can be.
///
/// It takes the descriptor over: `close()` closes it, and so does letting go of the
/// watch.
///
/// On macOS this is `FileHandle`, whose handlers are called on a queue of its own.
/// A handler is called again and again for as long as the descriptor can be read, or
/// written to, and it is set: at its end a descriptor counts as readable for good, so
/// whoever reads the end takes the handler away.
nonisolated final class DescriptorWatch: Sendable {
    private let handle: FileHandle

    /// - Parameter descriptor: The descriptor to watch, which is the watch's from
    ///   here on.
    init(_ descriptor: Int32) {
        handle = FileHandle(fileDescriptor: descriptor, closeOnDealloc: true)
    }

    /// Has the handler called whenever the descriptor can be read, on any thread, or
    /// with `nil` no longer.
    func whenReadable(_ handler: (@Sendable () -> Void)?) {
        guard let handler else {
            handle.readabilityHandler = nil

            return
        }

        handle.readabilityHandler = { _ in
            handler()
        }
    }

    /// Has the handler called whenever the descriptor can be written to, on any
    /// thread, or with `nil` no longer.
    func whenWritable(_ handler: (@Sendable () -> Void)?) {
        guard let handler else {
            handle.writeabilityHandler = nil

            return
        }

        handle.writeabilityHandler = { _ in
            handler()
        }
    }

    /// Closes the descriptor. Whoever set a handler takes it away first.
    func close() {
        try? handle.close()
    }
}

#endif
