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
/// itself, and no rules have a phone refused. So nothing is said by leaving something out: that an
/// app does nothing to a message is `send`, that nothing counts as seen `never`, and that a kind
/// never is active an empty list. The names and types here are for good; the values are not.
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

        /// The app is active when one of these holds. With an empty list it never is. An entry
        /// without a condition, `{}`, always holds: the app counts for as long as it is connected
        /// and speaks. One that cannot be read is left out, and never becomes such a one; and a
        /// list of which nothing can be read counts as left out whole, as it is a later phone's,
        /// with conditions of a form that is not known here.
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

            active = container.forgiving(Entries.self, forKey: .active)?.entries
        }
    }

    /// A list of entries as it is read. One with a condition that cannot be read, or with too
    /// many, never holds, and is left out: without the condition alone it would hold more often
    /// than was meant.
    private struct Entries: Decodable {
        /// `nil` when there were some and none can be read.
        let entries: [App.Entry]?

        init(from decoder: any Decoder) throws {
            let sent = try [Forgiving<App.Entry>](from: decoder)
            let read = sent.compactMap(\.value).filter { $0.count <= CatalogPushRules.mostConditions }

            entries = read.isEmpty && !sent.isEmpty ? nil : Array(read.prefix(CatalogPushRules.mostEntries))
        }
    }

    /// What an active app does to a message about a state.
    public enum Act: String, CaseIterable, Sendable {
        /// It is kept until nobody is there any more.
        case hold

        /// It is kept while the tab is on that app's screen, and else sent.
        case holdVisible = "hold_visible"

        case send

        /// It is never sent when the app was active as it happened: done with as soon as the app
        /// says that it had heard of it (`CatalogClient.Heard`), however short a while ago it began
        /// and whether or not the app goes then. Until the app says so it is kept, as by `hold`.
        case drop
    }

    /// What says that the person saw something at an app, which is then done with.
    public enum Seen: String, CaseIterable, Sendable {
        /// An input at that computer, made when the app had heard of it (`CatalogClient.Heard`).
        case input

        /// The tab was on the screen of that app, which had heard of it.
        case visible

        /// Both: an input at that computer, in any app, made when the app had heard of it
        /// (`CatalogClient.Heard.input`), and the tab on the screen of the app as it says so. A tab
        /// that somebody left between the input and the word is not there any more, and one that
        /// they went to is there by an input that is later than the first.
        case inputVisible = "input_visible"

        case never
    }

    /// When a phone is told of one state.
    public struct State: Codable, Equatable, Sendable {
        /// How many seconds the state has to last.
        public var wait: Int?

        /// When an app counts for this state, by its kind, in place of `App.active`, which it is
        /// for a kind that is not here. How long an app counts without a word or a connection is
        /// the app's (`silent`, `gone`).
        public var active: [String: [App.Entry]]?

        /// For how many seconds from its beginning a message is held at most: then it is sent
        /// though somebody is there, once the state lasted `wait`, and without `settle`. Without it
        /// a message is held for as long as somebody is there.
        public var longest: Int?

        /// What an active app does, by its kind: an `Act`. `while` on the wire.
        public var whileActive: [String: String]?

        /// What counts as seen, by the kind of the app: a `Seen`.
        public var seen: [String: String]?

        public init(
            wait: Int? = nil,
            active: [String: [App.Entry]]? = nil,
            longest: Int? = nil,
            whileActive: [String: Act]? = nil,
            seen: [String: Seen]? = nil
        ) {
            self.wait = wait
            self.active = active
            self.longest = longest
            self.whileActive = whileActive?.mapValues(\.rawValue)
            self.seen = seen?.mapValues(\.rawValue)
        }

        private enum CodingKeys: String, CodingKey {
            case wait
            case active
            case longest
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
            active = container.forgiving(namesOf: Entries.self, forKey: .active)?.compactMapValues(\.entries)
            longest = container.forgiving(Int.self, forKey: .longest)
            whileActive = container.forgiving(namesOf: String.self, forKey: .whileActive)
            seen = container.forgiving(namesOf: String.self, forKey: .seen)
        }
    }

    // MARK: Its limits

    /// A number outside its limits is taken for the nearest that is in them, by the agent.
    public static let withinLimits = 10...3_600
    public static let silentLimits = 30...600
    public static let goneLimits = 0...600
    public static let settleLimits = 0...3_600
    public static let waitLimits = 0...3_600
    public static let longestLimits = 0...86_400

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
    /// says nothing. While somebody uses a Mac the phone is quiet, and with the app on a phone in
    /// front it is quiet about the tab on the screen. Whatever was on a phone's screen was seen,
    /// also a question that is left without an answer. An input at a Mac shows only that what
    /// finished was seen: a question or a failure that still stands is told once the Mac was left.
    ///
    /// They never get a `longest`, nor an `active` for a state, in no later version either. What
    /// a phone leaves out is as it is here, and a phone from before leaves both out: it has no word
    /// to say that it wants none, and would be told by rules that nobody chose.
    public static let usual = CatalogPushRules(
        apps: [
            CatalogClient.mac: App(active: [[CatalogClient.idle: .within(120)]], silent: 150, gone: 20),
            CatalogClient.iphone: usualPhone,
            CatalogClient.android: usualPhone,
        ],
        settle: 10,
        states: [
            "blocked": State(wait: 10, whileActive: usualActs, seen: usuallySeen(atMac: .never)),
            "error": State(wait: 10, whileActive: usualActs, seen: usuallySeen(atMac: .never)),
            "done": State(wait: 10, whileActive: usualActs, seen: usuallySeen(atMac: .input)),
        ]
    )

    /// An app on a phone, whichever: the phones differ in nothing here.
    private static let usualPhone = App(active: [[CatalogClient.front: .isSo(true)]], silent: 60, gone: 20)

    private static let usualActs: [String: Act] = [
        CatalogClient.mac: .hold, CatalogClient.iphone: .holdVisible, CatalogClient.android: .holdVisible,
    ]

    private static func usuallySeen(atMac: Seen) -> [String: Seen] {
        [CatalogClient.mac: atMac, CatalogClient.iphone: .visible, CatalogClient.android: .visible]
    }
}
