//
//  CatalogClient.swift
//  Zutto
//

/// What an app tells the agent of a machine about itself (`client`): facts, and never what
/// follows from them. The agent alone decides by them when a phone is told, so another rule
/// needs no other app.
///
/// ```
/// {"app":"9A0E…","facts":{"dark":false,"front":true,"idle":12},"heard":{"input":"3w5e11264sgsf-117","now":"3w5e11264sgsf-118"},
///  "kind":"mac","visible":["8F3A…"]}
/// {"app":"9A0E…","away":"quit","facts":{"idle":0},"heard":{"input":"3w5e11264sgsf-118"},"kind":"mac"}
/// ```
///
/// Each one takes the place of everything the app said before: what it leaves out is not known.
/// It is said again whenever something changes, and now and then though nothing does.
///
/// An app and an agent are of different versions, so everything in it is forgiving: a fact, an
/// id or a word that cannot be read costs only itself. Without `app` or `kind` it says nothing,
/// which is the agent's to answer (65). The names and types here are for good.
public nonisolated struct CatalogClient: Codable, Equatable, Sendable {
    /// One thing an app knows of itself or of the computer it runs on.
    public enum Fact: Codable, Equatable, Sendable {
        /// Something is so, or is not.
        case flag(Bool)

        /// Something was so many seconds ago, when it was said. **Whoever takes it lets it go
        /// on counting.** That is what every number here means, also of a fact that an agent
        /// does not know, so that a rule about one needs no newer agent.
        case secondsAgo(Int)

        public init(from decoder: any Decoder) throws {
            let container = try decoder.singleValueContainer()

            if let flag = try? container.decode(Bool.self) {
                self = .flag(flag)

                return
            }

            let seconds = try container.decode(Int.self)

            guard CatalogClient.secondsAgo.contains(seconds) else {
                throw DecodingError.dataCorruptedError(in: container, debugDescription: "\(seconds) is no time ago")
            }

            self = .secondsAgo(seconds)
        }

        public func encode(to encoder: any Encoder) throws {
            var container = encoder.singleValueContainer()

            switch self {
            case .flag(let flag): try container.encode(flag)
            case .secondsAgo(let seconds): try container.encode(seconds)
            }
        }
    }

    /// What an app had heard from the agent, as the marks of its events (`CatalogEvent.mark`),
    /// given back as they are.
    ///
    /// A word can be under way for a while, and by the time it arrives something else may have
    /// happened. So when it arrives says nothing of what the person saw: they can have seen only
    /// what the app had heard. Without a mark, or with one of another agent, it had heard nothing.
    public struct Heard: Codable, Equatable, Sendable {
        /// The last mark the app had when it says this: goes with `visible`.
        public var now: String?

        /// The last one it had when the last input was made: goes with `idle`. An input from before
        /// an event was heard shows nothing of it, also when the app has heard it by now.
        public var input: String?

        public init(now: String? = nil, input: String? = nil) {
            self.now = now
            self.input = input
        }

        private enum CodingKeys: String, CodingKey {
            case now
            case input
        }

        public init(from decoder: any Decoder) {
            self.init()

            guard let container = try? decoder.container(keyedBy: CodingKeys.self) else {
                return
            }

            now = Self.kept(container.forgiving(String.self, forKey: .now))
            input = Self.kept(container.forgiving(String.self, forKey: .input))
        }

        private static func kept(_ mark: String?) -> String? {
            mark.flatMap { $0.utf8.count <= CatalogClient.longestMark ? $0 : nil }
        }
    }

    // MARK: The words there are

    /// The kinds of apps. Others come later, and an agent takes one it does not know.
    public static let mac = "mac"
    public static let iphone = "iphone"
    public static let android = "android"

    /// How long ago the last input at the computer was, in any app, rounded up.
    public static let idle = "idle"

    /// Whether the app is the one in front.
    public static let front = "front"

    /// Whether the computer's screens are dark.
    public static let dark = "dark"

    /// Why an app goes (`away`): it is quit, or its computer goes to sleep.
    public static let quit = "quit"
    public static let sleep = "sleep"

    // MARK: Its limits

    /// How long ago something can have been, in seconds.
    public static let secondsAgo = 0...86_400

    /// How many facts are taken, the first by their names, and how many of the ids on the screen.
    public static let mostFacts = 64
    public static let mostVisible = 64

    /// How many bytes a kind or the name of a fact has at most.
    public static let longestWord = 32

    /// How many bytes an id has at most: a longer one is left out.
    public static let longestID = 64

    /// How many bytes a mark has at most: a longer one is none.
    public static let longestMark = 64

    // MARK: What it says

    /// This run of the app, or this phone: a UUID. After a new connection the same one is the
    /// same app.
    public var app: String?

    /// What kind of app it is.
    public var kind: String?

    /// What it knows, by name.
    public var facts: [String: Fact]

    /// The tabs of this machine whose terminal can be read on that screen, with nothing over it,
    /// by their sessions' ids. That is all it says, for every kind of app: whether the app is in
    /// front is said by `front` alone.
    public var visible: [String]

    /// What the app had heard from the agent.
    public var heard: Heard

    /// Why the app goes now, or `nil` while it stays: until it speaks again it counts for
    /// nothing, whatever its facts say. A word that is not known is `quit`.
    public var away: String?

    public init(app: String? = nil, kind: String? = nil, facts: [String: Fact] = [:], visible: [String] = [], heard: Heard = Heard(), away: String? = nil) {
        self.app = app
        self.kind = kind
        self.facts = facts
        self.visible = visible
        self.heard = heard
        self.away = away
    }

    private enum CodingKeys: String, CodingKey {
        case app
        case kind
        case facts
        case visible
        case heard
        case away
    }

    /// Never fails: what is no object at all says nothing.
    public init(from decoder: any Decoder) {
        self.init()

        guard let container = try? decoder.container(keyedBy: CodingKeys.self) else {
            return
        }

        app = container.forgiving(String.self, forKey: .app)
        kind = container.forgiving(String.self, forKey: .kind)
        away = container.forgiving(String.self, forKey: .away)
        heard = container.forgiving(Heard.self, forKey: .heard) ?? Heard()
        visible = Array((container.forgiving(listOf: String.self, forKey: .visible) ?? [])
            .filter { $0.utf8.count <= Self.longestID }
            .prefix(Self.mostVisible))

        let named = (container.forgiving(namesOf: Fact.self, forKey: .facts) ?? [:])
            .filter { !$0.key.isEmpty && $0.key.utf8.count <= Self.longestWord }
            .sorted { $0.key < $1.key }
            .prefix(Self.mostFacts)

        facts = Dictionary(uniqueKeysWithValues: named.map { ($0.key, $0.value) })
    }

    public func encode(to encoder: any Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)

        try container.encodeIfPresent(app, forKey: .app)
        try container.encodeIfPresent(kind, forKey: .kind)
        try container.encode(facts, forKey: .facts)
        try container.encodeIfPresent(away, forKey: .away)

        if !visible.isEmpty {
            try container.encode(visible, forKey: .visible)
        }

        if heard != Heard() {
            try container.encode(heard, forKey: .heard)
        }
    }
}
