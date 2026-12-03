//
//  SessionEventDecoder.swift
//  Hangar
//

/// Reads the frames a session sent, on the side with the window, one at a time and in
/// the order they came.
///
/// It keeps what one frame alone does not say: whether the session said `hello` yet,
/// the bytes of a paint that arrive ahead of its message, and whether the session reads
/// the output with the same emulator as the window, which a paint's fingerprint needs.
/// After it threw, it is not to be used again: the connection is over.
nonisolated struct SessionEventDecoder {
    /// The most bytes one paint may have. A scrollback of 10 000 lines of 300 colored
    /// cells is a few megabytes, so this is far more than any paint, and little
    /// enough to refuse a session that sends without end.
    static let maxPaint = 256 << 20

    /// The emulator the window reads the output with.
    private let emulator: String

    /// The most bytes this reader takes for one paint.
    private let maxPaint: Int

    /// What the session said of itself, once it has.
    private var hello: WireHello?

    /// The bytes of a paint whose message has not come yet.
    private var paintBytes: [UInt8] = []

    /// - Parameters:
    ///   - emulator: The emulator on this side, to compare the session's with.
    ///   - maxPaint: The most bytes one paint may have. A test hands in a small one.
    init(emulator: String = EmulatorIdentity.current, maxPaint: Int = SessionEventDecoder.maxPaint) {
        self.emulator = emulator
        self.maxPaint = maxPaint
    }

    /// Reads one frame.
    ///
    /// - Returns: What the session told with it, or `nil` for a frame that says
    ///   nothing by itself, as a part of a paint, or that is skipped: one of a kind,
    ///   on a channel or with a type of message this build does not know.
    /// - Throws: `WireError` for a frame that is known and wrong, or out of place.
    mutating func decode(_ frame: WireFrame) throws(WireError) -> SessionEvent? {
        let channel = WireChannel(rawValue: frame.channel)
        let isMessage = channel == .control && frame.kind == WireFrame.data
        let isPaint = channel == .paint && frame.kind == WireFrame.data

        guard hello != nil || isMessage else {
            throw .helloExpected
        }

        guard paintBytes.isEmpty || isMessage || isPaint else {
            throw .paintInterrupted
        }

        switch (channel, frame.kind) {
        case (.control, WireFrame.data):
            return try event(from: WireJSON.decode(SessionMessage.self, from: frame.payload))

        case (.control, WireFrame.close):
            return .closed(Self.close(from: frame.payload))

        case (.terminal, WireFrame.data):
            return .output(.shellPrinted(frame.payload, read: frame.payload.count))

        case (.appText, WireFrame.data):
            return .output(.appPrinted(frame.payload))

        case (.paint, WireFrame.data):
            guard paintBytes.count + frame.payload.count <= maxPaint else {
                throw .paintTooLarge(limit: maxPaint)
            }

            paintBytes.append(contentsOf: frame.payload)

            return nil

        default:
            return nil
        }
    }

    /// Why the session ends the connection. A reason that cannot be read is no
    /// reason, and the connection ends all the same.
    private static func close(from payload: [UInt8]) -> WireClose {
        (try? WireJSON.decode(WireClose.self, from: payload)) ?? WireClose(reason: "", message: "")
    }

    private mutating func event(from message: SessionMessage) throws(WireError) -> SessionEvent? {
        let kind = SessionMessage.Kind(rawValue: message.type)

        guard let hello else {
            guard kind == .hello else {
                throw .helloExpected
            }

            let said = try Self.body(message.hello, of: .hello)

            self.hello = said

            return .hello(said)
        }

        // Only a paint's own message may follow its bytes.
        guard paintBytes.isEmpty || kind == .painted else {
            throw .paintInterrupted
        }

        guard let kind else {
            return nil
        }

        switch kind {
        case .hello: throw .helloRepeated
        case .processes: return .output(.processesChanged(message.processes))
        case .failedToStart: return try .output(.shellFailedToStart(Self.body(message.reason, of: kind)))
        case .exited: return .output(.shellExited(code: message.code))
        case .painted:
            let wire = try Self.body(message.paint, of: kind)

            return try .output(.painted(paint(from: wire, comparable: hello.emulator == emulator && !emulator.isEmpty)))

        case .detached: return .output(.detached)
        case .title: return try .output(.titleChanged(Self.body(message.title, of: kind)))
        case .programStatus:
            let records = try Self.body(message.programStatus, of: kind)

            // A record with a state this build does not know is left out.
            return .output(.programStatusChanged(records.compactMap(\.record)))


        case .alternateScreen: return try .output(.alternateScreenChanged(Self.body(message.active, of: kind)))
        }
    }

    /// The paint a message describes, with the bytes that came ahead of it.
    ///
    /// - Parameter comparable: Whether the session's emulator is the window's. If
    ///   not, the paint keeps no fingerprint: the two are not made the same way.
    private mutating func paint(from wire: WirePaint, comparable: Bool) throws(WireError) -> RelayPaint {
        var paint = try wire.paint(dividing: paintBytes)

        paintBytes = []

        if !comparable {
            paint.fingerprint = nil
        }

        return paint
    }

    /// What a message of a known type carries, which it has to.
    private static func body<Body>(_ body: Body?, of kind: SessionMessage.Kind) throws(WireError) -> Body {
        guard let body else {
            throw .missingBody(type: kind.rawValue)
        }

        return body
    }
}
