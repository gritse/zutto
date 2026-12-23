//
//  WindowRequest+Frames.swift
//  Zutto
//

// How a window's requests travel. What is typed, what the app shows and the credit are
// bytes in frames of their own, because they are frequent or large. Everything else is
// rare and small, and goes as a JSON message on the control channel.

nonisolated extension WindowRequest {
    /// The request as frames, in the order they are sent.
    public var frames: [WireFrame] {
        switch self {
        case .hello(let hello): [WindowMessage(.hello, hello: hello).frame]
        case .start(let start): [WindowMessage(.start, start: start).frame]
        case .write(let bytes): WireFrame.split(bytes[...], on: .terminal)
        case .resize(let size): [WindowMessage(.resize, size: size).frame]
        case .restyle(let colors, let ifChanged): [WindowMessage(.restyle, colors: colors, ifChanged: ifChanged).frame]
        case .attach: [WindowMessage(.attach).frame]
        case .detach: [WindowMessage(.detach).frame]
        case .show(let bytes): WireFrame.split(bytes[...], on: .appText)
        case .clearProgramStatus: [WindowMessage(.clearProgramStatus).frame]
        case .giveBack(let bytes): Self.credit(bytes)
        case .terminate: [WindowMessage(.terminate).frame]
        case .close: [WireFrame(.control, kind: WireFrame.close)]
        }
    }

    /// Credit for bytes that were shown. Nothing shown is not worth a frame.
    private static func credit(_ bytes: Int) -> [WireFrame] {
        guard bytes > 0 else {
            return []
        }

        let number = WireFrame.littleEndian(UInt32(clamping: bytes))

        return [WireFrame(.terminal, kind: WireFrame.credit, payload: number)]
    }

    /// Reads a frame a window sent.
    ///
    /// - Returns: The request, or `nil` for a frame that is skipped: one of a kind,
    ///   on a channel or with a type of message this build does not know.
    /// - Throws: `WireError` for a frame that is known and wrong, also for one with a
    ///   number out of bounds (`WireLimits`).
    package static func decode(_ frame: WireFrame) throws(WireError) -> WindowRequest? {
        switch (WireChannel(rawValue: frame.channel), frame.kind) {
        case (.control, WireFrame.data):
            try request(from: WireJSON.decode(WindowMessage.self, from: frame.payload))

        case (.control, WireFrame.close):
            .close

        case (.terminal, WireFrame.data):
            .write(frame.payload)

        case (.terminal, WireFrame.credit):
            try credit(from: frame.payload)

        case (.appText, WireFrame.data):
            .show(frame.payload)

        default:
            nil
        }
    }

    private static func credit(from payload: [UInt8]) throws(WireError) -> WindowRequest {
        guard let bytes = WireFrame.littleEndian(payload[...]) else {
            throw .malformedCredit(payload.count)
        }

        return .giveBack(Int(bytes))
    }

    private static func request(from message: WindowMessage) throws(WireError) -> WindowRequest? {
        guard let kind = WindowMessage.Kind(rawValue: message.type) else {
            return nil
        }

        switch kind {
        case .hello: return try .hello(body(message.hello, of: kind))
        case .start: return try .start(body(message.start, of: kind))
        case .resize:
            let size = try body(message.size, of: kind)

            try WireLimits.check(size)

            return .resize(size)

        case .restyle:
            let colors = try body(message.colors, of: kind)

            try WireLimits.check(colors)

            return .restyle(colors, ifChanged: message.ifChanged ?? false)

        case .attach: return .attach
        case .detach: return .detach
        case .clearProgramStatus: return .clearProgramStatus
        case .terminate: return .terminate
        }
    }

    /// What a message of a known type carries, which it has to.
    private static func body<Body>(_ body: Body?, of kind: WindowMessage.Kind) throws(WireError) -> Body {
        guard let body else {
            throw .missingBody(type: kind.rawValue)
        }

        return body
    }
}
