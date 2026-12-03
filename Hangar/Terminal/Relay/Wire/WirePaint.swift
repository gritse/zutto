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
    var programStatus: [WireProgramStatus]
    var isShowingAlternateScreen: Bool

    /// Absent when the session has none to give. One that cannot be read counts as
    /// absent too: another emulator may make its fingerprint of other parts, and
    /// then the paint is not compared, which is no reason to end the connection.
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

    init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)

        steps = try container.decode([Step].self, forKey: .steps)
        title = try container.decodeIfPresent(String.self, forKey: .title)
        programStatus = try container.decode([WireProgramStatus].self, forKey: .programStatus)
        isShowingAlternateScreen = try container.decode(Bool.self, forKey: .isShowingAlternateScreen)
        fingerprint = try? container.decodeIfPresent(ScreenFingerprint.self, forKey: .fingerprint)
        uncompared = try container.decode([String].self, forKey: .uncompared)
    }

    /// What a message says of a paint.
    init(_ paint: RelayPaint) {
        steps = paint.steps.map { Step(cols: $0.cols, rows: $0.rows, bytes: $0.bytes.count) }
        title = paint.title
        programStatus = paint.programStatus.map(WireProgramStatus.init)
        isShowingAlternateScreen = paint.isShowingAlternateScreen
        fingerprint = paint.fingerprint
        uncompared = paint.uncompared.map(\.rawValue)
    }

    /// How many bytes the steps say they take together, for the error that says they
    /// do not. A sum too large for a number is the largest number, and a step that
    /// takes fewer than none counts as taking none.
    private var announced: Int {
        steps.reduce(0) { sum, step in
            let (total, overflowed) = sum.addingReportingOverflow(max(step.bytes, 0))

            return overflowed ? .max : total
        }
    }

    /// The paint again, with the bytes that arrived ahead of the message.
    ///
    /// Every number is checked before it is used: a step takes no fewer bytes than
    /// none and no more than are left, and its size is one a terminal may have.
    ///
    /// - Throws: `WireError.paintMismatch` when the steps do not take exactly the
    ///   bytes that arrived, and `.malformedMessage` for a size out of bounds.
    func paint(dividing bytes: [UInt8]) throws(WireError) -> RelayPaint {
        var rest = bytes[...]
        var divided: [RelayPaintStep] = []

        for step in steps {
            try WireLimits.check(cols: step.cols, rows: step.rows)

            guard step.bytes >= 0, step.bytes <= rest.count else {
                throw .paintMismatch(announced: announced, arrived: bytes.count)
            }

            divided.append(RelayPaintStep(cols: step.cols, rows: step.rows, bytes: Array(rest.prefix(step.bytes))))
            rest = rest.dropFirst(step.bytes)
        }

        guard rest.isEmpty else {
            throw .paintMismatch(announced: announced, arrived: bytes.count)
        }

        return RelayPaint(
            steps: divided,
            title: title,
            programStatus: programStatus.compactMap(\.record),
            isShowingAlternateScreen: isShowingAlternateScreen,
            fingerprint: fingerprint,
            uncompared: uncompared.compactMap(ScreenFingerprint.Part.init(rawValue:))
        )
    }
}
