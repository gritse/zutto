//
//  SessionEventDecoder.swift
//  Zutto
//

/// Reads the frames a session sent, on the side with the window, one at a time and in
/// the order they came.
///
/// It keeps what one frame alone does not say: whether the session said `hello` yet,
/// the bytes of a paint that arrive ahead of its message, and what the two sides
/// agreed on, which says whether a paint's fingerprint means the same on both.
/// After it threw, it is not to be used again: the connection is over.
public nonisolated struct SessionEventDecoder {
    /// The most bytes one paint may have. A scrollback of 10 000 lines of 300 colored
    /// cells is a few megabytes, so this is far more than any paint, and little
    /// enough to refuse a session that sends without end.
    public static let maxPaint = 256 << 20

    /// What the window and the session have in common, once whoever reads the
    /// session's `hello` has worked it out. Until then, and between two sides that
    /// do not make a paint the same way, a paint keeps no fingerprint.
    public var agreement: WireAgreement?

    /// The most bytes this reader takes for one paint.
    private let maxPaint: Int

    /// What the session said of itself, once it has.
    private var hello: WireHello?

    /// The bytes of a paint whose message has not come yet.
    private var paintBytes: [UInt8] = []

    /// - Parameter maxPaint: The most bytes one paint may have. A test hands in a
    ///   small one.
    public init(maxPaint: Int = SessionEventDecoder.maxPaint) {
        self.maxPaint = maxPaint
    }

    /// Reads one frame.
    ///
    /// - Returns: What the session told with it, or `nil` for a frame that says
    ///   nothing by itself, as a part of a paint, or that is skipped: one of a kind,
    ///   on a channel or with a type of message this build does not know.
    /// - Throws: `WireError` for a frame that is known and wrong, or out of place.
    public mutating func decode(_ frame: WireFrame) throws(WireError) -> SessionEvent? {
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

        guard hello != nil else {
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

            return try .output(.painted(paint(from: wire, comparable: agreement?.comparesPaints ?? false)))

        case .detached: return .output(.detached)
        case .title: return try .output(.titleChanged(Self.body(message.title, of: kind)))
        case .programStatus:
            let records = try Self.body(message.programStatus, of: kind)

            // A record with a state this build does not know is left out.
            return .output(.programStatusChanged(records.compactMap(\.record)))

        case .alternateScreen: return try .output(.alternateScreenChanged(Self.body(message.active, of: kind)))
        case .window: return try .window(Self.body(message.zutto, of: kind))
        case .directoryReported: return .output(.directoryReported)
        }
    }

    /// The paint a message describes, with the bytes that came ahead of it.
    ///
    /// - Parameter comparable: Whether the session makes a paint and its fingerprint
    ///   as the window does. If not, the paint keeps no fingerprint.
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
