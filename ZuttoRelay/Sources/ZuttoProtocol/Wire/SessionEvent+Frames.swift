//
//  SessionEvent+Frames.swift
//  Zutto
//

// How what a session tells travels. What the shell printed and what the app shows are
// bytes in frames of their own, and so are the bytes of a paint. Everything else is rare
// and small, and goes as a JSON message on the control channel.
//
// How many bytes the shell printed for an output (`read`) does not travel. The window
// credits the bytes it was sent, and the session gives back the rest itself.

nonisolated extension SessionEvent {
    /// The event as frames, in the order they are sent.
    package var frames: [WireFrame] {
        switch self {
        case .hello(let hello):
            Self.message(.hello) { $0.hello = hello }

        case .output(let output):
            Self.frames(of: output)

        case .closed(let close):
            [WireFrame(.control, kind: WireFrame.close, payload: WireJSON.encode(close))]

        case .window(let zutto):
            Self.message(.window) { $0.zutto = zutto }
        }
    }

    private static func frames(of output: RelayOutput) -> [WireFrame] {
        switch output {
        case .shellPrinted(let bytes, _):
            WireFrame.split(bytes[...], on: .terminal)

        case .appPrinted(let bytes):
            WireFrame.split(bytes[...], on: .appText)

        case .painted(let paint):
            frames(of: paint)

        // The same message: a window need not know why it is told.
        case .processesChanged(let processes), .windowConnected(let processes):
            message(.processes) { $0.processes = processes }

        case .shellFailedToStart(let reason):
            message(.failedToStart) { $0.reason = reason }

        case .shellExited(let code):
            message(.exited) { $0.code = code }

        case .detached:
            message(.detached)

        case .titleChanged(let title):
            message(.title) { $0.title = title }

        case .programStatusChanged(let records):
            message(.programStatus) { $0.programStatus = records.map(WireProgramStatus.init) }

        case .alternateScreenChanged(let isActive):
            message(.alternateScreen) { $0.active = isActive }

        case .directoryReported:
            message(.directoryReported)
        }
    }

    /// A paint: the bytes of its steps, one after the other, and then the message that
    /// says how they divide. A paint without bytes is its message alone.
    private static func frames(of paint: RelayPaint) -> [WireFrame] {
        let bytes = paint.steps.flatMap(\.bytes)
        let painted = message(.painted) { $0.paint = WirePaint(paint) }

        guard !bytes.isEmpty else {
            return painted
        }

        return WireFrame.split(bytes[...], on: .paint) + painted
    }

    /// A message of one type as its frame, with what `fill` gives it to carry.
    private static func message(
        _ kind: SessionMessage.Kind,
        _ fill: (inout SessionMessage) -> Void = { _ in }
    ) -> [WireFrame] {
        var message = SessionMessage(kind)

        fill(&message)

        return [message.frame]
    }
}
