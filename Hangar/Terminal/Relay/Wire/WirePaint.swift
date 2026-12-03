//
//  WirePaint.swift
//  Hangar
//

/// A paint as it is written in a message: everything of a `RelayPaint` but the bytes of
/// its steps. Those travel ahead of the message, one step's after the other on the
/// paint channel, and each step here says how many of them are its own.
nonisolated struct WirePaint: Codable, Equatable, Sendable {
    /// One step of the paint: the size a fresh terminal is given, and how many of the
    /// paint's bytes it then reads.
    struct Step: Codable, Equatable, Sendable {
        var cols: Int
        var rows: Int
        var bytes: Int

        private enum CodingKeys: String, CodingKey {
            case cols, rows, bytes
        }
    }

    var steps: [Step]
    var title: String?
    var programStatus: [RelayProgramStatus]
    var isShowingAlternateScreen: Bool

    /// Absent when the session has none to give, or the reader none to compare with.
    var fingerprint: ScreenFingerprint?

    /// The parts of the fingerprint that are not expected to agree, by name. Names,
    /// so that a part this build does not know is left out and not an error.
    var uncompared: [String]

    private enum CodingKeys: String, CodingKey {
        case steps, title
        case programStatus = "program_status"
        case isShowingAlternateScreen = "alternate_screen"
        case fingerprint, uncompared
    }

    /// What a message says of a paint.
    init(_ paint: RelayPaint) {
        steps = paint.steps.map { Step(cols: $0.cols, rows: $0.rows, bytes: $0.bytes.count) }
        title = paint.title
        programStatus = paint.programStatus
        isShowingAlternateScreen = paint.isShowingAlternateScreen
        fingerprint = paint.fingerprint
        uncompared = paint.uncompared.map(\.rawValue)
    }

    /// The paint again, with the bytes that arrived ahead of the message.
    ///
    /// - Throws: `WireError.paintMismatch` when the steps do not take exactly the
    ///   bytes that arrived.
    func paint(dividing bytes: [UInt8]) throws(WireError) -> RelayPaint {
        let announced = steps.reduce(0) { $0 + max($1.bytes, 0) }

        guard announced == bytes.count, steps.allSatisfy({ $0.bytes >= 0 }) else {
            throw .paintMismatch(announced: announced, arrived: bytes.count)
        }

        var rest = bytes[...]
        var divided: [RelayPaintStep] = []

        for step in steps {
            divided.append(RelayPaintStep(cols: step.cols, rows: step.rows, bytes: Array(rest.prefix(step.bytes))))
            rest = rest.dropFirst(step.bytes)
        }

        return RelayPaint(
            steps: divided,
            title: title,
            programStatus: programStatus,
            isShowingAlternateScreen: isShowingAlternateScreen,
            fingerprint: fingerprint,
            uncompared: uncompared.compactMap(ScreenFingerprint.Part.init(rawValue:))
        )
    }
}
