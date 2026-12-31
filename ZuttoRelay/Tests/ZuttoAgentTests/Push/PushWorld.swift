//
//  PushWorld.swift
//  ZuttoAgentTests
//

@testable import ZuttoAgent
@testable import ZuttoProtocol
@testable import ZuttoRelay

/// One made-up history, in whole seconds (`PushWorldTests` says what it is held to).
nonisolated struct PushWorld {
    struct Counts: CustomStringConvertible {
        var needs = 0
        var sent = 0
        var seen = 0
        var dropped = 0
        var withdrawn = 0
        var words = 0
        var restarts = 0
        var sleeps = 0
        var clocks = 0
        var hangs = 0
        var unheard = 0
        var crashes = 0

        mutating func add(_ other: Counts) {
            for part in [\Counts.needs, \.sent, \.seen, \.dropped, \.withdrawn, \.words, \.restarts, \.sleeps, \.clocks, \.hangs, \.unheard, \.crashes] {
                self[keyPath: part] += other[keyPath: part]
            }
        }

        var description: String {
            "\(needs) needs, \(sent) messages, \(seen) seen, \(dropped) dropped, \(withdrawn) withdrawn, \(words) words, \(restarts) restarts, \(sleeps) sleeps, \(clocks) clocks set, \(hangs) hangs, \(unheard) ends unheard, \(crashes) crashes"
        }
    }

    // MARK: What there is

    /// One name under which an app knows the machine, with the one connection it has over it.
    private struct Way {
        /// Its number, in the order in which all were made.
        var connection: Int?
        var connectsAt: Int?

        /// Nothing gets through until then, and since when all does.
        var hangsUntil = 0
        var healthySince = 0

        /// When the app finds that nothing comes, and gives the connection up.
        var givesUpAt: Int?
        var endIsUnheard = false

        /// A connection hands everything on in order: when the last thing each way arrives.
        var arrivesAt = 0
        var hearsAt = 0

        /// Whether nothing was said on it yet.
        var owesWord = false

        /// What the app heard over it of the agent's reports: up to which one, in which run of the
        /// agent, and when.
        var heard: [(at: Int, report: Int, run: Int)] = []

        func report(at moment: Int, run: Int) -> Int? {
            heard.last { $0.at <= moment }.flatMap { $0.run == run ? $0.report : nil }
        }
    }

    /// An app, as it is in truth.
    private struct App {
        let id: String
        let kind: String
        var ways: [Way]
        var isRunning = true
        var input = -10_000

        /// Since when no two inputs were more than twenty seconds apart.
        var typesSince = 0

        /// Whether it is in front, and which tab can be read in it.
        var front = false
        var tab: Int?
        var shownSince = 0

        /// What it said last: when, of which input, and of what is shown. The phone speaks at once
        /// when it hears of the tab it shows.
        var saidAt = -10_000
        var saidInput = -10_000
        var said: (front: Bool, tab: Int?)?
        var speaksAtOnce = false

        var isPhone: Bool {
            kind != CatalogClient.mac
        }
    }

    /// Something a phone may be told of, for as long as it stands.
    private struct Stand {
        let record: String
        let state: String
        let began: Int

        /// By the clock of its machine, as its record says it.
        let beganWall: Int

        /// Which report told of it, in which run of the agent.
        var report = 0
        var run = 0

        /// Whether the clock was set since, and whether the agent then started again: it takes it
        /// for older or younger than it is, or for over, which are cases that are left as they are.
        var isClockSet = false
        var isAgeWrong = false

        /// The phones for which an app said that it was seen, whether the word arrived or not, and
        /// those for which one arrived that the agent has to believe; and the same of an app by
        /// which a phone wants it dropped.
        var maySeen: Set<String> = []
        var isSeen: Set<String> = []
        var mayDrop: Set<String> = []
        var isDropped: Set<String> = []
    }

    private struct Tab {
        let session: String
        var state = "working"
        var entered: [String: Int] = [:]
        var changed = 0
        var stands: [Stand] = []

        /// A task of the program's, with a record of its own.
        var task: (state: String, entered: [String: Int])?

        /// What the two ask, in truth, and how the session's terminal tells one question from the
        /// next.
        var asks = Asking()
        var taskAsks = Asking()
        var questions = ProgramQuestions()
    }

    /// The question of a program or of a task, by the machine's clock: each is another one, but
    /// only three in a row that come quickly are told apart.
    private struct Asking {
        private(set) var number = 0
        private var since = 0
        private var quick = 0

        /// - Returns: Whether the next question is one of its own.
        mutating func next(isBehindAnother: Bool, at wall: Int) -> Bool {
            quick = isBehindAnother && wall - since < 10_000 ? quick + 1 : 0
            number += 1
            since = wall

            return quick <= 3
        }
    }

    private struct Key: Hashable {
        let phone: String
        let need: PushNeed
    }

    private struct Pair: Hashable {
        let phone: String
        let session: String
    }

    /// Something on its way to the agent.
    /// What a word shows, by the rules of the phones.
    private struct Shows {
        var seen: [Key] = []
        var dropped: [Key] = []
    }

    private enum Post {
        /// What an app says, when it said it, and for which phones it shows what as seen or to be
        /// dropped.
        case word(CatalogClient, app: Int, connection: Int, heard: PushHeard, said: Int, shows: Shows)
        case end(connection: Int)
    }

    /// Something on its way to an app.
    private struct Telling {
        let at: Int
        let report: Int
        let run: Int
        let app: Int
        let way: Int
        let connection: Int
        let tab: Int?
    }

    // MARK: How long it goes

    static let length = 2_520

    /// Behind that everybody is away for so long, and nothing happens any more.
    static let end = 900

    /// After how long without anything on a connection an app gives it up, and how long something
    /// can be under way when it arrives at all.
    private static let givesUp = 16

    /// What is to be dropped is held until the app says that it heard of it.
    private static let holding = ["hold", "hold_visible", "drop"]
    private static let phones = [PushDeciderBench.phone, PushDeciderBench.otherPhone]

    private(set) var counts = Counts()
    private(set) var problems: [String] = []

    /// Whether it is printed as it goes.
    private let isTold: Bool

    private var numbers: PushNumbers
    private var decider: PushDecider
    private var now = 0
    private var offset = 0
    private var apps: [App]
    private var tabs: [Tab]
    private var rules: [String: PushWorldRules] = [:]

    private var connections = 0
    private var began = 0
    private var posts: [(at: Int, post: Post)] = []
    private var tellings: [Telling] = []

    /// Where the person is: at an app by its place, or nowhere.
    private var place: Int?
    private var movesAt = 0
    private var nextInput = 0

    /// How often the agent started, when it did and woke last, and until when its machine sleeps.
    private var run = 0
    private var agentStarted = 0
    private var wokeAt = -10_000
    private var sleepsUntil = 0

    /// The messages on their way, with when they arrive, what arrived, and when the last one did.
    private var underWay: [Key: Int] = [:]
    private var arrived: Set<Key> = []
    private var lastArrival: [Pair: Int] = [:]

    private var ear = PushWorldEar()

    /// Until when each was certainly held, and perhaps; and for how long it could have been sent.
    private var heldUntil: [Key: Int] = [:]
    private var perhapsHeldUntil: [Key: Int] = [:]
    private var waited: [Key: Int] = [:]

    init(seed: Int, isTold: Bool = false) {
        self.isTold = isTold
        numbers = PushNumbers(seed &* 7_919)
        decider = PushDecider(at: PushMoment(wall: PushDeciderBench.start, steady: 0))

        // An iPhone in one history, an Android phone in the next.
        let phone = seed.isMultiple(of: 2) ? CatalogClient.iphone : CatalogClient.android

        // The first Mac lists the machine under two names, and the phone does now and then.
        apps = [
            App(id: "mac-1", kind: CatalogClient.mac, ways: [Way(connectsAt: 1), Way(connectsAt: 1)]),
            App(id: "mac-2", kind: CatalogClient.mac, ways: [Way(connectsAt: 1)]),
            App(id: "phone", kind: phone, ways: Array(repeating: Way(connectsAt: 1), count: numbers.isOnce(in: 3) ? 2 : 1)),
        ]
        tabs = (0..<3).map { Tab(session: "S\($0)") }

        // One phone has the usual rules, and the other one some at random.
        rules[Self.phones[0]] = PushWorldRules(sent: CatalogPushRules())
        rules[Self.phones[1]] = PushWorldRules.drawn(for: phone, with: &numbers)
    }

    /// The phones ask a millisecond after a second, so that no clock is set back to the very moment
    /// they did, by which what begins right then would be from before.
    private var moment: PushMoment {
        PushMoment(wall: PushDeciderBench.start + (now + offset) * 1_000 + (now == 0 ? 1 : 0), steady: now * 1_000)
    }

    private var isAgentAwake: Bool {
        now >= sleepsUntil
    }

    mutating func play() {
        if isTold {
            print("rules: \(rules[Self.phones[1]]?.sent ?? CatalogPushRules())")
        }

        for phone in Self.phones {
            take(.subscribed(phone: phone, states: ["blocked", "error", "done"], rules: rules[phone]?.sent, isReachedAnew: false))
        }

        // A session that is first heard of after the clock was set back is one of the cases that are
        // left as they are.
        for index in tabs.indices {
            report(index)
        }

        for second in 1...Self.length + Self.end {
            now = second

            if second < Self.length {
                moveThePerson()
                haveTheNetworkDoSomething()
                haveTheAppsDoSomething()
                haveTheMachineDoSomething()
            } else if second == Self.length {
                everybodyGoes()
            }

            if now == sleepsUntil {
                wokeAt = now
                take(.woke)
            }

            work()
            connect()
            hear()
            speak()

            if isAgentAwake {
                deliver()
                receive()

                if let next = decider.nextLook, next <= now * 1_000 {
                    take(.timePassed)
                }

                reckon()
            }
        }

        findWhatIsLost()
    }

    // MARK: The person

    private mutating func moveThePerson() {
        if now >= movesAt {
            place = numbers.one(of: [0, 0, 1, 2, 2, 2, nil, nil])
            movesAt = now + (place == nil && numbers.isOnce(in: 2) ? numbers.number(330...700) : numbers.number(5...260))
            nextInput = now
            show(2, front: place == 2 && apps[2].isRunning, tab: numbers.one(of: [0, 1, 2, 0, 1, 2, nil]))

            if let place, place != 2, apps[place].isRunning {
                show(place, front: !numbers.isOnce(in: 3), tab: numbers.one(of: [0, 1, 2, nil]))
            }
        }

        guard let place, now >= nextInput, apps[place].isRunning || place != 2 else {
            return
        }

        nextInput = now + (numbers.isOnce(in: 12) ? numbers.number(60...200) : numbers.number(1...20))

        if now - apps[place].input > 20 {
            apps[place].typesSince = now
        }

        apps[place].input = now

        if apps[place].isRunning, numbers.isOnce(in: 6) {
            show(place, front: place == 2 || !numbers.isOnce(in: 4), tab: numbers.one(of: [0, 1, 2, nil]))
        }
    }

    /// What an app shows from now on: of the phone nothing can be read while it is not in front.
    private mutating func show(_ index: Int, front: Bool, tab: Int?) {
        let tab = apps[index].isPhone && !front ? nil : tab

        if apps[index].tab != tab || apps[index].front != front {
            apps[index].shownSince = now
        }

        apps[index].front = front
        apps[index].tab = tab
    }

    private mutating func everybodyGoes() {
        place = nil

        for index in apps.indices {
            show(index, front: false, tab: nil)
        }
    }

    // MARK: The network, the apps and the machine

    private mutating func haveTheNetworkDoSomething() {
        for index in apps.indices {
            for way in apps[index].ways.indices where apps[index].ways[way].connection != nil && apps[index].ways[way].hangsUntil <= now {
                guard numbers.isOnce(in: apps[index].isPhone ? 90 : 400) else {
                    continue
                }

                if apps[index].isPhone, numbers.isOnce(in: 2) {
                    // It goes to another network and has a new connection at once, while what it said
                    // last on the old one arrives late, and the end of that one much later.
                    say(index, on: way, after: numbers.number(3...Self.givesUp))
                    end(index, way, heardAfter: numbers.isOnce(in: 3) ? numbers.number(300...3_000) : numbers.number(20...300))
                    apps[index].ways[way].connectsAt = now + 1
                } else if numbers.isOnce(in: 3) {
                    end(index, way, heardAfter: 0)
                    apps[index].ways[way].connectsAt = now + numbers.number(1...40)
                } else {
                    hang(index, way, for: numbers.isOnce(in: 2) ? numbers.number(2...30) : numbers.number(30...900), endIsUnheard: numbers.isOnce(in: 2))
                }
            }
        }
    }

    private mutating func hang(_ index: Int, _ way: Int, for seconds: Int, endIsUnheard: Bool) {
        counts.hangs += 1
        apps[index].ways[way].hangsUntil = now + seconds
        apps[index].ways[way].healthySince = .max
        apps[index].ways[way].givesUpAt = seconds > Self.givesUp ? now + Self.givesUp : nil
        apps[index].ways[way].endIsUnheard = endIsUnheard
    }

    /// The app has this connection no more. The agent hears of its end after so long.
    private mutating func end(_ index: Int, _ way: Int, heardAfter delay: Int) {
        guard let connection = apps[index].ways[way].connection else {
            return
        }

        counts.unheard += delay >= 300 ? 1 : 0
        posts.append((max(now + delay, apps[index].ways[way].arrivesAt), .end(connection: connection)))
        apps[index].ways[way].connection = nil
        apps[index].ways[way].healthySince = .max
        apps[index].ways[way].givesUpAt = nil
    }

    private mutating func haveTheAppsDoSomething() {
        for index in apps.indices where apps[index].isRunning && numbers.isOnce(in: 900) {
            var isUnheard = false

            switch numbers.number(0...2) {
            case 0:
                say(index, away: CatalogClient.quit)

            case 1 where !apps[index].isPhone:
                say(index, away: CatalogClient.sleep)
                isUnheard = true

            default:
                counts.crashes += 1
            }

            // The last word is on its way before the end of its connection.
            let back = now + numbers.number(20...400)

            for way in apps[index].ways.indices {
                end(index, way, heardAfter: isUnheard ? numbers.number(300...3_000) : 2)
                apps[index].ways[way].connectsAt = back + numbers.number(0...3)
                apps[index].ways[way].hangsUntil = 0
            }

            apps[index].isRunning = false
            apps[index].said = nil
            show(index, front: false, tab: apps[index].isPhone ? nil : apps[index].tab)

            if place == index {
                place = nil
            }
        }
    }

    private mutating func haveTheMachineDoSomething() {
        guard isAgentAwake else {
            return
        }

        if numbers.isOnce(in: 1_200) {
            restart()
        }

        if numbers.isOnce(in: 1_500) {
            counts.sleeps += 1

            let time = numbers.isOnce(in: 3) ? 0 : numbers.number(10...1_500)

            sleepsUntil = min(now + time, Self.length + 60)

            if time == 0 {
                wokeAt = now
                take(.woke)
            }

            // Whoever is connected finds nobody there any more.
            for index in apps.indices {
                for way in apps[index].ways.indices where apps[index].ways[way].connection != nil && sleepsUntil > now {
                    hang(index, way, for: max(sleepsUntil - now, apps[index].ways[way].hangsUntil - now), endIsUnheard: false)
                }
            }
        }

        if numbers.isOnce(in: 1_500) {
            counts.clocks += 1
            offset += numbers.number(-3_000...3_000)

            for index in tabs.indices {
                for stand in tabs[index].stands.indices {
                    tabs[index].stands[stand].isClockSet = true
                }
            }
        }
    }

    /// The agent starts again: it knows what it kept, and who was there has to connect anew.
    private mutating func restart() {
        counts.restarts += 1
        run += 1
        decider = PushDecider(phones: decider.phones, sessions: Set(tabs.map(\.session)), at: moment)
        agentStarted = now
        ear = PushWorldEar()
        posts = []
        underWay = [:]
        lastArrival = [:]

        for index in apps.indices {
            for way in apps[index].ways.indices {
                if apps[index].isRunning {
                    apps[index].ways[way].connectsAt = max(now, apps[index].ways[way].hangsUntil) + numbers.number(1...12)
                }

                apps[index].ways[way].connection = nil
                apps[index].ways[way].givesUpAt = nil
                apps[index].ways[way].healthySince = .max
            }
        }

        // The wait after a start takes the place of the one after somebody left.
        heldUntil = [:]
        perhapsHeldUntil = [:]

        for index in tabs.indices {
            for stand in tabs[index].stands.indices {
                // It went on to something else, and the program seems to have worked or asked since,
                // by a clock that was set back.
                let busy = max(tabs[index].entered["working"] ?? 0, tabs[index].entered["blocked"] ?? 0)
                let isBehindAnother = tabs[index].stands[stand].record.isEmpty && tabs[index].state != tabs[index].stands[stand].state
                    && busy > tabs[index].stands[stand].beganWall

                if tabs[index].stands[stand].isClockSet || isBehindAnother {
                    tabs[index].stands[stand].isAgeWrong = true
                }

                tabs[index].stands[stand].report = 0
            }

            report(index)
        }
    }

    // MARK: The programs

    private mutating func work() {
        guard now < Self.length, isAgentAwake else {
            return
        }

        for index in tabs.indices where now > tabs[index].changed + 3 {
            if let state = nextState(of: tabs[index], isOnThePhone: apps[2].tab == index) {
                tabs[index].changed = now
                enter(state, in: index)
                report(index)
            } else if numbers.isOnce(in: 120) {
                workOnATask(of: index)
                report(index)
            }
        }
    }

    private mutating func nextState(of tab: Tab, isOnThePhone: Bool) -> String? {
        switch tab.state {
        case "working": numbers.isOnce(in: isOnThePhone ? 40 : 90) ? numbers.one(of: ["blocked", "done", "done", "error"]) : nil
        // Now and then another question takes the place of the one that was answered, and often of one
        // that came a moment ago.
        case "blocked" where now < tab.changed + 10: numbers.isOnce(in: 12) ? "blocked" : nil
        case "blocked": numbers.isOnce(in: 200) ? numbers.one(of: ["working", "blocked", "blocked", "done"]) : nil
        case "idle": numbers.isOnce(in: 400) ? "working" : nil
        default: numbers.isOnce(in: 200) ? numbers.one(of: ["working", "idle", tab.state == "done" ? "error" : "done"]) : nil
        }
    }

    /// The session's terminal reads what the programs say now.
    ///
    /// - Returns: The records that it says ask something else than before.
    private mutating func read(_ index: Int) -> Set<String> {
        let tab = tabs[index]
        var reports = [ProgramQuestions.Report(id: "", isBlocked: tab.state == "blocked", kind: nil, message: "\(tab.asks.number)")]

        if let task = tab.task {
            reports.append(ProgramQuestions.Report(id: "task", isBlocked: task.state == "blocked", kind: nil, message: "\(tab.taskAsks.number)"))
        }

        return tabs[index].questions.take(reports, at: moment.wall)
    }

    private mutating func enter(_ state: String, in index: Int) {
        let isBehindAnother = tabs[index].state == "blocked" && state == "blocked"
        let isItsOwn = state != "blocked" || tabs[index].asks.next(isBehindAnother: isBehindAnother, at: moment.wall)

        tabs[index].state = state

        let isRenewed = read(index).contains("")

        if isBehindAnother, isRenewed != isItsOwn {
            complain("question \(tabs[index].asks.number) of \(tabs[index].session) is \(isRenewed ? "" : "not ")told apart")
        }

        guard isItsOwn else {
            return
        }

        let beganWall = beginning()

        tabs[index].entered[state] = beganWall

        switch state {
        case "working":
            tabs[index].stands.removeAll { $0.record.isEmpty }

        case "blocked":
            tabs[index].stands.removeAll { $0.record.isEmpty }
            stand(state, record: "", beganWall, in: index)

        case "idle":
            break

        default:
            tabs[index].stands.removeAll { $0.record.isEmpty && ($0.state == "blocked" || $0.state == state) }
            stand(state, record: "", beganWall, in: index)
        }
    }

    private mutating func workOnATask(of index: Int) {
        guard let task = tabs[index].task else {
            tabs[index].task = ("working", ["working": beginning()])

            return
        }

        guard !numbers.isOnce(in: 4) else {
            tabs[index].stands.removeAll { !$0.record.isEmpty }
            tabs[index].task = nil
            _ = read(index)

            return
        }

        let state = task.state == "working" || numbers.isOnce(in: 3) ? "blocked" : "working"
        let isBehindAnother = task.state == "blocked" && state == "blocked"
        let isItsOwn = state != "blocked" || tabs[index].taskAsks.next(isBehindAnother: isBehindAnother, at: moment.wall)

        tabs[index].task = (state, task.entered)

        if read(index).contains("task") != (isBehindAnother && isItsOwn) {
            complain("question \(tabs[index].taskAsks.number) of the task in \(tabs[index].session) is not told apart as it is")
        }

        guard isItsOwn else {
            return
        }

        let beganWall = beginning()

        tabs[index].stands.removeAll { !$0.record.isEmpty }
        tabs[index].task = (state, task.entered.merging([state: beganWall]) { $1 })

        if state == "blocked" {
            stand(state, record: "task", beganWall, in: index)
        }
    }

    /// When something begins now, by the machine's clock: never the very moment of something else,
    /// also when the clock was set back, as it counts in milliseconds.
    private mutating func beginning() -> Int {
        began += 1

        return moment.wall - began % 900
    }

    private mutating func stand(_ state: String, record: String, _ beganWall: Int, in index: Int) {
        counts.needs += 1
        tabs[index].stands.append(Stand(record: record, state: state, began: now, beganWall: beganWall))
    }

    private mutating func report(_ index: Int) {
        var records = [CatalogProgramStatus(id: "", state: tabs[index].state, app: "claude", entered: tabs[index].entered)]

        if let task = tabs[index].task {
            records.append(CatalogProgramStatus(id: "task", state: task.state, app: "claude", entered: task.entered))
        }

        take(.reported(session: tabs[index].session, records: records))

        for stand in tabs[index].stands.indices where tabs[index].stands[stand].report == 0 {
            tabs[index].stands[stand].report = decider.reports
            tabs[index].stands[stand].run = run
        }

        noteWhoMayHold(index)

        for app in apps.indices {
            for way in apps[app].ways.indices {
                tell(app, way, about: index)
            }
        }
    }

    // MARK: What the apps hear

    /// The agent tells an app how far it took reports: one after the other, and once its network is
    /// back where that hangs, or never.
    private mutating func tell(_ index: Int, _ number: Int, about tab: Int? = nil) {
        let way = apps[index].ways[number]

        guard let connection = way.connection, way.hangsUntil <= now + Self.givesUp - 5 else {
            return
        }

        let at = max(max(now, way.hangsUntil) + numbers.number(0...2), way.hearsAt)

        apps[index].ways[number].hearsAt = at
        tellings.append(Telling(at: at, report: decider.reports, run: run, app: index, way: number, connection: connection, tab: tab))
    }

    private mutating func hear() {
        let due = tellings.filter { $0.at <= now }

        tellings.removeAll { $0.at <= now }

        for telling in due where apps[telling.app].ways[telling.way].connection == telling.connection {
            apps[telling.app].ways[telling.way].heard.append((now, telling.report, telling.run))

            if apps[telling.app].isPhone, let tab = telling.tab, apps[telling.app].tab == tab {
                apps[telling.app].speaksAtOnce = true
            }
        }
    }

    // MARK: Connections

    private mutating func connect() {
        for index in apps.indices {
            for number in apps[index].ways.indices {
                if apps[index].ways[number].givesUpAt == now {
                    let back = apps[index].ways[number].hangsUntil
                    let isUnheard = apps[index].ways[number].endIsUnheard

                    end(index, number, heardAfter: isUnheard ? numbers.number(300...3_000) : back - now + numbers.number(0...100))
                    apps[index].ways[number].connectsAt = back + numbers.number(1...5)
                } else if apps[index].ways[number].connection != nil, apps[index].ways[number].hangsUntil == now {
                    apps[index].ways[number].healthySince = now
                }

                guard let connectsAt = apps[index].ways[number].connectsAt, now >= connectsAt, isAgentAwake else {
                    continue
                }

                connections += 1
                apps[index].isRunning = true
                apps[index].ways[number].connectsAt = nil
                apps[index].ways[number].connection = connections
                apps[index].ways[number].hangsUntil = 0
                apps[index].ways[number].healthySince = now
                apps[index].ways[number].arrivesAt = now
                apps[index].ways[number].hearsAt = now
                apps[index].ways[number].owesWord = true

                // All there is, as it subscribes.
                tell(index, number)
            }
        }
    }

    // MARK: What the apps say

    /// An app says its facts on every way when what it shows changed, and now and then: a Mac looks
    /// every five seconds and speaks when what is known of its last input is twenty seconds old, or
    /// after a minute; a phone every twenty seconds while it is in front. A new connection hears it
    /// at once.
    private mutating func speak() {
        for index in apps.indices where apps[index].isRunning {
            let app = apps[index]
            let sinceSaid = now - app.saidAt
            var isDue = app.speaksAtOnce || app.said.map { $0 != (app.front, app.tab) } ?? true

            if app.isPhone {
                isDue = isDue || (app.front && sinceSaid >= 20)
            } else if (now + index) % 5 == 0 {
                isDue = isDue || (app.input > app.saidInput && now - app.saidInput >= 20) || (sinceSaid >= 60 && now - app.input < 3_600)
            }

            if isDue {
                say(index)
            } else {
                for way in app.ways.indices where app.ways[way].owesWord && app.ways[way].connection != nil {
                    say(index, on: way)
                }
            }
        }
    }

    private mutating func say(_ index: Int, away: String? = nil) {
        apps[index].saidAt = now
        apps[index].saidInput = apps[index].input
        apps[index].said = (apps[index].front, apps[index].tab)
        apps[index].speaksAtOnce = false

        for way in apps[index].ways.indices {
            say(index, on: way, away: away)
        }
    }

    private mutating func say(_ index: Int, on number: Int, away: String? = nil, after delay: Int? = nil) {
        let app = apps[index]
        let way = app.ways[number]

        guard let connection = way.connection else {
            return
        }

        var client = CatalogClient(kind: app.kind, away: away)

        client.facts[CatalogClient.front] = .flag(app.front)

        if !app.isPhone {
            client.facts[CatalogClient.idle] = .secondsAgo(min(now - app.input, 86_400))
        }

        client.visible = app.tab.map { [tabs[$0].session] } ?? []
        apps[index].ways[number].owesWord = false
        counts.words += 1

        let heard = PushHeard(now: way.report(at: now, run: run), input: way.report(at: app.input, run: run))
        let shows = whatIsShown(by: client, heard)

        // While it hangs a word waits, and arrives once the network is back, perhaps after the first
        // ones on the next connection; or never.
        guard way.hangsUntil <= now + Self.givesUp - 5 else {
            return
        }

        let at = max(max(now, way.hangsUntil) + (delay ?? numbers.number(0...2)), way.arrivesAt)

        apps[index].ways[number].arrivesAt = at
        posts.append((at, .word(client, app: index, connection: connection, heard: heard, said: now, shows: shows)))
    }

    /// What this word shows that the person saw, or was there for so that a phone wants it dropped, by
    /// each phone's rules: judged as it is said, which is when the app knows it.
    private mutating func whatIsShown(by client: CatalogClient, _ heard: PushHeard) -> Shows {
        var shows = Shows()
        let kind = client.kind ?? ""

        for index in tabs.indices {
            for number in tabs[index].stands.indices where tabs[index].stands[number].run == run && tabs[index].stands[number].report > 0 {
                let stand = tabs[index].stands[number]
                let isShown = client.visible.contains(tabs[index].session)
                let knew = heard.now.map { $0 >= stand.report } ?? false
                let knewAtTheInput = heard.input.map { $0 >= stand.report } ?? false

                for phone in Self.phones {
                    guard let rule = rules[phone]?.state(stand.state).kind(kind), rule.counts(client) else {
                        continue
                    }

                    if rule.act == "drop", knew {
                        tabs[index].stands[number].mayDrop.insert(phone)
                        shows.dropped.append(key(phone, tabs[index].session, stand))
                    }

                    let isSeen = switch rule.seen {
                    case "input": knewAtTheInput
                    case "visible": isShown && knew
                    case "input_visible": isShown && knewAtTheInput
                    default: false
                    }

                    if isSeen {
                        tabs[index].stands[number].maySeen.insert(phone)
                        shows.seen.append(key(phone, tabs[index].session, stand))
                    }
                }
            }
        }

        return shows
    }

    // MARK: What the agent hears

    /// What arrives at the agent in this second, in the order it was said.
    private mutating func deliver() {
        let due = posts.filter { $0.at <= now }

        posts.removeAll { $0.at <= now }

        // Whoever goes in this second was there until then, and be it between two words.
        for (_, post) in due {
            tabs.indices.forEach { noteWhoMayHold($0) }

            switch post {
            case .end(let connection):
                ear.hangUp(connection, at: now)
                take(.hungUp(connection: connection))

            case .word(let client, let app, let connection, let heard, let said, let shows):
                let kind = client.kind ?? ""
                let known = ear.hear(client, of: apps[app].id, kind: kind, on: connection, said: said, at: now)

                // Who closed a lid is not waited for.
                if client.away == CatalogClient.sleep {
                    heldUntil = [:]
                }

                if known.isCertain {
                    believe(shows)
                }

                take(.said(client, app: apps[app].id, kind: kind, heard: heard, connection: connection))
            }
        }
    }

    private mutating func believe(_ shows: Shows) {
        for index in tabs.indices {
            for number in tabs[index].stands.indices {
                for phone in Self.phones {
                    let key = key(phone, tabs[index].session, tabs[index].stands[number])

                    if shows.seen.contains(key) {
                        counts.seen += tabs[index].stands[number].isSeen.insert(phone).inserted ? 1 : 0
                    }

                    if shows.dropped.contains(key) {
                        counts.dropped += tabs[index].stands[number].isDropped.insert(phone).inserted ? 1 : 0
                    }
                }
            }
        }
    }

    // MARK: What the decider orders

    private mutating func take(_ happening: PushHappening) {
        let orders = decider.take(happening, at: moment)

        if isTold, happening != .timePassed || !orders.isEmpty {
            print("\(now) (clock \(offset)): \(happening)\n    -> \(orders), next \(decider.nextLook.map { $0 / 1_000 } ?? -1)")
        }

        for order in orders {
            switch order {
            case .send(let need, let phone):
                send(Key(phone: phone, need: need))

            case .withdraw(let need, let phone):
                counts.withdrawn += 1

                // It may have arrived just then.
                if underWay.removeValue(forKey: Key(phone: phone, need: need)) != nil, numbers.isOnce(in: 2) {
                    arrive(Key(phone: phone, need: need))
                }

            case .forget(let phone):
                complain("\(phone) is forgotten")
            }
        }

        if let next = decider.nextLook, next <= now * 1_000, happening == .timePassed {
            complain("it wants to be asked again at once")
        }
    }

    private mutating func receive() {
        for (key, at) in underWay.sorted(by: { ($0.key.phone, $0.key.need.session) < ($1.key.phone, $1.key.need.session) }) where at <= now {
            underWay[key] = nil
            arrive(key)
        }
    }

    private mutating func arrive(_ key: Key) {
        arrived.insert(key)
        lastArrival[Pair(phone: key.phone, session: key.need.session)] = now
        take(.answered(key.need, phone: key.phone, .sent))
    }

    private mutating func send(_ key: Key) {
        counts.sent += 1

        // Now and then the server cannot be reached for a while.
        underWay[key] = now + (numbers.isOnce(in: 12) ? numbers.number(40...300) : numbers.number(0...3))

        guard let index = tabs.firstIndex(where: { $0.session == key.need.session }), let rules = rules[key.phone] else {
            return
        }

        let state = key.need.state.rawValue

        guard let stand = tabs[index].stands.first(where: { $0.record == key.need.record && $0.state == state && $0.beganWall == key.need.began }) else {
            // Its end is an earlier moment than its beginning by a clock that was set back, and the
            // agent did not see it end: another of the cases that are left.
            let busy = [tabs[index].entered["working"], tabs[index].entered["blocked"]].compactMap(\.self).max()

            if !key.need.record.isEmpty || key.need.state == .blocked || busy.map({ $0 > key.need.began }) ?? true {
                complain("\(key.need) does not stand")
            }

            return
        }

        let what = "\(tabs[index].session) \(stand.record) \(state) of second \(stand.began) is sent to \(key.phone.suffix(1))"

        if arrived.contains(key) {
            complain("\(what) twice")
        }

        if stand.isSeen.contains(key.phone) {
            complain("\(what), and was seen")
        }

        let rule = rules.state(state)

        if stand.isDropped.contains(key.phone) {
            complain("\(what), and was to be dropped")
        }

        if now < stand.began + rule.wait, !stand.isAgeWrong {
            complain("\(what) before \(rule.wait) s")
        }

        if now < max(agentStarted, wokeAt) + 30, agentStarted + wokeAt > -10_000 {
            complain("\(what) in the first half a minute")
        }

        let isOver = rule.longest.map { now >= stand.began + $0 || stand.isAgeWrong } ?? false

        if let held = heldUntil[key], now < held + rules.settle, !isOver {
            complain("\(what), was held until \(held), and is sent before \(rules.settle) s after it")
        }

        if key.phone == Self.phones[0] {
            findWhoIsThere(index, what)
        }
    }

    /// By the usual rules nothing is sent to somebody who sits at a Mac, or looks at the tab on the
    /// phone, over a connection that works: whatever else the agent takes for a connection.
    private mutating func findWhoIsThere(_ index: Int, _ what: String) {
        for app in apps where app.isRunning {
            let all = Set(app.ways.compactMap { $0.healthySince <= now ? $0.connection : nil })

            guard let way = app.ways.filter({ $0.connection != nil && $0.healthySince < .max }).max(by: { ($0.connection ?? 0) < ($1.connection ?? 0) }),
                  let connection = way.connection
            else {
                continue
            }

            // The end of a newer one that died the agent did not hear of: it needs a while to find
            // out, in which the person has to go on.
            let isDoubted = ear.isKeptQuiet(connection, of: app.id, at: now)
                || ear.openConnections(of: app.id).contains { $0 > connection && !all.contains($0) }

            if app.isPhone {
                if app.tab == index, !isDoubted, way.healthySince <= app.shownSince, app.shownSince <= now - 4 {
                    complain("\(what), and is on its screen since \(app.shownSince)")
                }
            } else if way.healthySince <= app.input - 3, app.input <= now - 8, app.input > now - 100,
                      !isDoubted || max(app.typesSince, way.healthySince) <= now - 100 {
                complain("\(what), and \(app.id) was touched at \(app.input)")
            }
        }
    }

    // MARK: What is held, dropped, late and lost

    private func key(_ phone: String, _ session: String, _ stand: Stand) -> Key {
        Key(phone: phone, need: PushNeed(session: session, record: stand.record, state: PushNeed.State(rawValue: stand.state) ?? .done, began: stand.beganWall))
    }

    private static func rank(_ state: String) -> Int {
        ["blocked", "error", "done"].firstIndex(of: state) ?? 3
    }

    /// Reckons for this second what is held, and what could be sent and is not.
    private mutating func reckon() {
        for index in tabs.indices {
            for phone in Self.phones {
                guard let rules = rules[phone] else {
                    continue
                }

                var ready: [(key: Key, rank: Int, began: Int)] = []

                for number in tabs[index].stands.indices {
                    let stand = tabs[index].stands[number]
                    let key = key(phone, tabs[index].session, stand)


                    guard !arrived.contains(key) else {
                        waited[key] = nil

                        continue
                    }

                    followWhoIsThere(key, stand, rules)

                    if isReady(key, tabs[index].stands[number], rules) {
                        ready.append((key, Self.rank(stand.state), stand.beganWall))
                    } else {
                        waited[key] = nil
                    }
                }

                findWhatIsLate(ready, for: Pair(phone: phone, session: tabs[index].session))
            }
        }
    }

    /// Notes what may be held of a tab at this moment, as it can be over before the second is.
    private mutating func noteWhoMayHold(_ index: Int) {
        let session = tabs[index].session

        for stand in tabs[index].stands {
            for phone in Self.phones {
                let key = key(phone, session, stand)

                guard let state = rules[phone]?.state(stand.state), !arrived.contains(key) else {
                    continue
                }

                if ear.mayDo(Self.holding, about: session, state, at: now) {
                    perhapsHeldUntil[key] = now + 1
                }
            }
        }
    }

    /// Follows who holds something in this second.
    private mutating func followWhoIsThere(_ key: Key, _ stand: Stand, _ rules: PushWorldRules) {
        let state = rules.state(stand.state)
        let session = key.need.session

        if ear.does(Self.holding, about: session, state, at: now) {
            heldUntil[key] = now + 1
        }

        if ear.mayDo(Self.holding, about: session, state, at: now) {
            perhapsHeldUntil[key] = now + 1
        }
    }

    /// Whether something could have been sent by now, whoever the agent takes for being there.
    private func isReady(_ key: Key, _ stand: Stand, _ rules: PushWorldRules) -> Bool {
        let state = rules.state(stand.state)
        let due = stand.began + state.wait

        guard !arrived.contains(key), !stand.isAgeWrong, !stand.maySeen.contains(key.phone), !stand.mayDrop.contains(key.phone) else {
            return false
        }

        let free = min(perhapsHeldUntil[key].map { $0 + rules.settle } ?? due, state.longest.map { stand.began + $0 } ?? .max)

        return now >= max(due, free, max(agentStarted, wokeAt) + 30)
    }

    /// Of what is ready one is under way, or was a moment ago: the most urgent, whatever else is
    /// tried already.
    private mutating func findWhatIsLate(_ ready: [(key: Key, rank: Int, began: Int)], for pair: Pair) {
        guard let first = ready.min(by: { ($0.rank, $0.began) < ($1.rank, $1.began) }) else {
            return
        }

        let current = underWay.keys.filter { $0.phone == pair.phone && $0.need.session == pair.session }.map { Self.rank($0.need.state.rawValue) }.min()

        guard current.map({ $0 > first.rank }) ?? true, now >= (lastArrival[pair] ?? -10_000) + 31 else {
            waited[first.key] = nil

            return
        }

        waited[first.key, default: 0] += 1

        if waited[first.key] == 4 {
            complain("\(first.key.need.session) \(first.key.need.record) \(first.key.need.state) of \(first.key.need.began % 10_000_000) could be sent to \(pair.phone.suffix(1)) for four seconds")
        }
    }

    /// At the end everybody was away for long: whatever stands arrived, but for what somebody can
    /// have seen.
    private mutating func findWhatIsLost() {
        for tab in tabs {
            for stand in tab.stands {
                for phone in Self.phones {
                    let key = key(phone, tab.session, stand)

                    if arrived.contains(key) || underWay[key] != nil || stand.isAgeWrong || stand.maySeen.contains(phone) || stand.mayDrop.contains(phone)
                        || (perhapsHeldUntil[key] ?? 0) > now {
                        continue
                    }

                    complain("\(tab.session) \(stand.record) \(stand.state) of second \(stand.began) is lost for \(phone.suffix(1))")
                }
            }
        }
    }

    private mutating func complain(_ what: String) {
        problems.append("second \(now): \(what)")
    }
}
