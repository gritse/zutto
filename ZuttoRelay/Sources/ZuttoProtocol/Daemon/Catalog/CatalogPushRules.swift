//
//  CatalogPushRules.swift
//  Zutto
//

/// When a phone is told of something it wants to hear of (`CatalogPush.states`): the rules by
/// which the agent of a machine decides, as the phone hands them over (`CatalogPush.rules`).
///
/// ```
/// {"apps":{"mac":{"active":[{"idle":120}],"gone":20,"silent":150},
///          "iphone":{"active":[{"front":true}],"gone":20,"silent":60}},
///  "settle":10,
///  "states":{"done":{"seen":{"iphone":"visible","mac":"input"},"wait":10,"while":{"iphone":"hold_visible","mac":"hold"}}}}
/// ```
///
/// Somebody counts as being there while an app that is connected to the machine is active, and
/// what an active app does to a message goes by its kind and the state. The names of the facts
/// in a condition are those of `CatalogClient`, also ones an agent never heard of.
///
/// Whatever is left out, cannot be read or is a word that is not known is as in `usual`, each by
/// itself, and no rules have a phone refused. The names and types here are for good; the values
/// are not.
public nonisolated struct CatalogPushRules: Codable, Equatable, Sendable {
    /// One condition on a fact of an app. It does not hold for an app that did not say the fact,
    /// nor when the fact is of the other type.
    public enum Condition: Codable, Equatable, Sendable {
        /// The fact is this.
        case isSo(Bool)

        /// It was less than so many seconds ago.
        case within(Int)

        public init(from decoder: any Decoder) throws {
            let container = try decoder.singleValueContainer()

            if let flag = try? container.decode(Bool.self) {
                self = .isSo(flag)
            } else {
                self = .within(try container.decode(Int.self))
            }
        }

        public func encode(to encoder: any Encoder) throws {
            var container = encoder.singleValueContainer()

            switch self {
            case .isSo(let flag): try container.encode(flag)
            case .within(let seconds): try container.encode(seconds)
            }
        }
    }

    /// When an app of a kind is active, which is while it is connected, said something lately
    /// and did not say that it goes, and one of these holds.
    public struct App: Codable, Equatable, Sendable {
        /// Conditions that all hold together, by the name of the fact.
        public typealias Entry = [String: Condition]

        /// The app is active when one of these holds. With none it never is.
        public var active: [Entry]?

        /// After how many seconds without a word it is not active any more.
        public var silent: Int?

        /// For how many seconds what it said stands once its connection ended.
        public var gone: Int?

        public init(active: [Entry]? = nil, silent: Int? = nil, gone: Int? = nil) {
            self.active = active
            self.silent = silent
            self.gone = gone
        }

        private enum CodingKeys: String, CodingKey {
            case active
            case silent
            case gone
        }

        public init(from decoder: any Decoder) {
            self.init()

            guard let container = try? decoder.container(keyedBy: CodingKeys.self) else {
                return
            }

            silent = container.forgiving(Int.self, forKey: .silent)
            gone = container.forgiving(Int.self, forKey: .gone)

            // An entry with a condition that cannot be read, or with too many, never holds, and
            // is left out: without the condition alone it would hold more often than was meant.
            active = container.forgiving(listOf: Entry.self, forKey: .active).map { entries in
                Array(entries.filter { $0.count <= CatalogPushRules.mostConditions }.prefix(CatalogPushRules.mostEntries))
            }
        }
    }

    /// What an active app does to a message about a state.
    public enum Act: String, CaseIterable, Sendable {
        /// It is kept until nobody is there any more.
        case hold

        /// It is kept while the tab is on that app's screen, and else sent.
        case holdVisible = "hold_visible"

        case send

        /// It is done with, and never sent.
        case drop
    }

    /// What says that the person saw something at an app, which is then done with.
    public enum Seen: String, CaseIterable, Sendable {
        /// An input at that computer, made when the app had heard of it (`CatalogClient.Heard`).
        case input

        /// The tab was on the screen of that app, which had heard of it.
        case visible

        case never
    }

    /// When a phone is told of one state.
    public struct State: Codable, Equatable, Sendable {
        /// How many seconds the state has to last.
        public var wait: Int?

        /// What an active app does, by its kind: an `Act`. `while` on the wire.
        public var whileActive: [String: String]?

        /// What counts as seen, by the kind of the app: a `Seen`.
        public var seen: [String: String]?

        public init(wait: Int? = nil, whileActive: [String: Act]? = nil, seen: [String: Seen]? = nil) {
            self.wait = wait
            self.whileActive = whileActive?.mapValues(\.rawValue)
            self.seen = seen?.mapValues(\.rawValue)
        }

        private enum CodingKeys: String, CodingKey {
            case wait
            case whileActive = "while"
            case seen
        }

        /// A word that is not known is kept as it is: a later agent, which reads what this one
        /// wrote down, may know it.
        public init(from decoder: any Decoder) {
            self.init()

            guard let container = try? decoder.container(keyedBy: CodingKeys.self) else {
                return
            }

            wait = container.forgiving(Int.self, forKey: .wait)
            whileActive = container.forgiving(namesOf: String.self, forKey: .whileActive)
            seen = container.forgiving(namesOf: String.self, forKey: .seen)
        }
    }

    // MARK: Its limits

    /// A number outside its limits is taken for the nearest that is in them, by the agent.
    public static let withinLimits = 10...3_600
    public static let silentLimits = 30...600
    public static let goneLimits = 0...600
    public static let settleLimits = 0...600
    public static let waitLimits = 0...600

    /// How many entries `active` has at most, the first of them, and how many conditions one has.
    public static let mostEntries = 4
    public static let mostConditions = 4

    /// How many bytes rules have at most as they are written: longer ones count as left out.
    public static let maxLength = 4_096

    // MARK: What it says

    /// When an app is active, by its kind. One of a kind that is not here, and not in `usual`,
    /// never is.
    public var apps: [String: App]?

    /// How many seconds after the last app that held a message stopped doing so it is sent:
    /// somebody who comes back meanwhile is not told.
    public var settle: Int?

    /// When a phone is told of each state, by its name.
    public var states: [String: State]?

    public init(apps: [String: App]? = nil, settle: Int? = nil, states: [String: State]? = nil) {
        self.apps = apps
        self.settle = settle
        self.states = states
    }

    private enum CodingKeys: String, CodingKey {
        case apps
        case settle
        case states
    }

    /// Never fails: what is no object at all has every rule left out.
    public init(from decoder: any Decoder) {
        self.init()

        guard let container = try? decoder.container(keyedBy: CodingKeys.self) else {
            return
        }

        apps = container.forgiving(namesOf: App.self, forKey: .apps)
        settle = container.forgiving(Int.self, forKey: .settle)
        states = container.forgiving(namesOf: State.self, forKey: .states)
    }

    /// Whether they are short enough to be taken.
    public var fits: Bool {
        DaemonLine.encoded(self).count - 1 <= Self.maxLength
    }

    // MARK: The usual rules

    /// The rules a phone sends when nobody changed them, and what an agent goes by where a phone
    /// says nothing. While somebody uses a Mac the phone is quiet. With the app on an iPhone in
    /// front it is quiet about the tab on the screen. What finished before an input at the Mac,
    /// or on the iPhone's screen, was seen; a question and a failure are told until they are over.
    public static let usual = CatalogPushRules(
        apps: [
            CatalogClient.mac: App(active: [[CatalogClient.idle: .within(120)]], silent: 150, gone: 20),
            CatalogClient.iphone: App(active: [[CatalogClient.front: .isSo(true)]], silent: 60, gone: 20),
        ],
        settle: 10,
        states: [
            "blocked": State(wait: 10, whileActive: usualActs, seen: [:]),
            "error": State(wait: 10, whileActive: usualActs, seen: [:]),
            "done": State(wait: 10, whileActive: usualActs, seen: [CatalogClient.mac: .input, CatalogClient.iphone: .visible]),
        ]
    )

    private static let usualActs: [String: Act] = [CatalogClient.mac: .hold, CatalogClient.iphone: .holdVisible]
}
