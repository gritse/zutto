//
//  TestMachine.swift
//  ZuttoMobileUITests
//

import XCTest

/// What `ZuttoEngine/Tools/test-app.sh` starts on the Mac for the tests that let the app
/// connect for real, and says in the environment: an `sshd` with a home folder of its own,
/// in it Zutto's agent with a catalog of its own, whose tabs run a shell in `folder`, and
/// before that server a network that fails when it is told to (`test-network.py`).
///
/// The Simulator's programs read and write the Mac's files, so a test sees there what
/// arrived.
///
/// There are two such computers. The app has the first; the other one is for a machine that
/// is edited to its address.
@MainActor
struct TestMachine {
    /// Each by what the names of its values begin with.
    enum Computer: String {
        case first = "ZUTTO_"
        case other = "ZUTTO_OTHER_"
    }

    /// What it is called in the app.
    static let name = "Test Machine"

    /// The port of the network before the server.
    let port: String
    let user: String

    /// The host key's fingerprint, as the server's script printed it.
    let fingerprint: String

    /// How many bytes each of the pictures has that are the newest photos in the Simulator.
    let bytesOfAPicture: Int

    private let keys: URL
    private let folder: URL
    private let network: URL

    /// What another Zutto asks of the agent is written into it, a request a line.
    private let asked: URL

    /// - Throws: A skip where the script did not start the tests.
    init(_ computer: Computer = .first) throws {
        let environment = ProcessInfo.processInfo.environment
        let begin = computer.rawValue

        guard let port = environment[begin + "LIVE_PORT"],
              let user = environment[begin + "SSHD_USER"],
              let fingerprint = environment[begin + "SSHD_FINGERPRINT"],
              let keys = environment[begin + "SSHD_KEYS"],
              let folder = environment[begin + "UI_FOLDER"],
              let asked = environment[begin + "SSHD_ASKED"],
              let network = environment[begin + "LIVE_NETWORK"],
              let picture = environment["ZUTTO_LIVE_PICTURE"].flatMap(Int.init),
              let device = environment["ZUTTO_LIVE_DEVICE"]
        else {
            throw XCTSkip("no machine was started for this test: run it with ZuttoEngine/Tools/test-app.sh")
        }

        // A Simulator that somebody uses may have their machines in it: the script makes one
        // for the tests alone, and an iPhone is none.
        guard environment["SIMULATOR_UDID"] == device else {
            throw Refusal.notTheTestsOwnSimulator
        }

        // A test writes into it: it is the test server's, never a person's.
        guard !keys.contains("/.ssh/"), keys.hasSuffix("/sshd/authorized_keys") else {
            throw Refusal.notATestsKeys
        }

        self.port = port
        self.user = user
        self.fingerprint = fingerprint
        self.bytesOfAPicture = picture
        self.keys = URL(filePath: keys)
        self.folder = URL(filePath: folder)
        self.network = URL(filePath: network)
        self.asked = URL(filePath: asked)
    }

    private enum Refusal: Error {
        case notTheTestsOwnSimulator
        case notATestsKeys
    }

    // MARK: The network

    /// Tells the network what it does from now on, and waits until it does: `pass`,
    /// `freeze`, `slow <ms>`, `refuse` or `cut`.
    func network(_ word: String, file: StaticString = #filePath, line: UInt = #line) {
        let asked = network.appending(path: "do")
        let new = network.appending(path: "do.new")

        do {
            try word.write(to: new, atomically: false, encoding: .utf8)
            try FileManager.default.moveItem(at: new, to: asked)
        } catch {
            XCTFail("the network was not told '\(word)': \(error)", file: file, line: line)
        }

        waitUntil("the network does '\(word)'", file: file, line: line) {
            !FileManager.default.fileExists(atPath: asked.path)
        }

        XCTAssertNotEqual(state, ["unknown"], "the network does not know '\(word)'", file: file, line: line)
    }

    /// How many connections the app has made since the script started.
    var connectionsMade: Int {
        count(at: 2)
    }

    /// How many are open.
    var connectionsOpen: Int {
        count(at: 1)
    }

    /// A number the network says. Without one the test fails: none would be taken for "no
    /// connection".
    private func count(at place: Int) -> Int {
        let state = state

        guard state.count == 3, let count = Int(state[place]) else {
            XCTFail("the network does not say how it is: \(state)")

            return -1
        }

        return count
    }

    private var state: [String] {
        let text = (try? String(contentsOf: network.appending(path: "state"), encoding: .utf8)) ?? ""

        return text.split(whereSeparator: \.isWhitespace).map(String.init)
    }

    // MARK: The keys that may log in

    var takesAKey: Bool {
        (try? String(contentsOf: keys, encoding: .utf8))?.contains("ecdsa-sha2-nistp256 ") == true
    }

    /// Takes every key away, and hands back what was there.
    func forgetKeys() throws -> String {
        let old = try String(contentsOf: keys, encoding: .utf8)

        try "".write(to: keys, atomically: false, encoding: .utf8)

        return old
    }

    func take(keys text: String) throws {
        try text.write(to: keys, atomically: false, encoding: .utf8)
    }

    /// Lets in whom another computer lets in.
    func takeKeys(of other: TestMachine) throws {
        try take(keys: String(contentsOf: other.keys, encoding: .utf8))
    }

    /// Puts the key that was copied in the app on the machine, as a person pastes it there.
    func pasteCopiedKey(file: StaticString = #filePath, line: UInt = #line) throws {
        try "".write(to: folder.appending(path: "copied"), atomically: true, encoding: .utf8)

        waitUntil("the copied key is on the machine", file: file, line: line) { takesAKey }
    }

    // MARK: What arrived

    /// What a shell wrote into a file of the tests' folder, in which it starts.
    func read(_ name: String) -> String? {
        try? String(contentsOf: folder.appending(path: name), encoding: .utf8)
    }

    /// The same once nothing was written into it for two seconds: what was on its way to a
    /// program when its connection went can still come.
    func readOnceStill(_ name: String, file: StaticString = #filePath, line: UInt = #line) -> String? {
        var text = read(name)
        var since = Date.now

        waitUntil("nothing more is written into \(name)", file: file, line: line) {
            let now = read(name)

            if now != text {
                text = now
                since = .now
            }

            return since.timeIntervalSinceNow < -2
        }

        return text
    }

    /// How many bytes each file of a message has that is on the machine, whole or in part.
    var filesOfMessages: [Int] {
        let folder = keys.deletingLastPathComponent().appending(path: "home/zutto-images", directoryHint: .isDirectory)
        let files = (try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: [.fileSizeKey])) ?? []

        return files.compactMap { try? $0.resourceValues(forKeys: [.fileSizeKey]).fileSize }
    }

    /// How often the app connected to a tab's session.
    var attaches: Int {
        read("attaches")?.split(whereSeparator: \.isNewline).count ?? 0
    }

    // MARK: Another Zutto

    /// The session the app connected to last, by the id in its socket's name.
    private func lastSession() throws -> String {
        let socket = try XCTUnwrap(read("attaches")?.split(whereSeparator: \.isNewline).last, "the app opened no tab")
        let id = try XCTUnwrap(socket.matches(of: /[0-9A-Fa-f]{8}(-[0-9A-Fa-f]{4}){3}-[0-9A-Fa-f]{12}/).last, "\(socket) names no session")

        return String(id.output.0)
    }

    /// Another window shows the session, for twenty seconds.
    func takeLastSession() throws {
        try lastSession().write(to: folder.appending(path: "take"), atomically: true, encoding: .utf8)
    }

    func closeLastSession() throws {
        try ask(#"{"ask":"close","id":1,"session":"\#(lastSession())"}"#)
    }

    /// Asks the agent for something, as another Zutto does.
    func ask(_ request: String) throws {
        try Self.write(request, to: asked)
    }

    nonisolated private static func write(_ request: String, to asked: URL) throws {
        let file = try FileHandle(forWritingTo: asked)

        defer {
            try? file.close()
        }

        try file.seekToEnd()
        try file.write(contentsOf: Data((request + "\n").utf8))
    }

    /// Has a workspace that runs nothing.
    func makeWorkspace(_ name: String) throws {
        try ask(#"{"ask":"create","id":1,"workspace":"\#(UUID().uuidString)","number":1,"name":"\#(name)"}"#)
    }

    /// What the agent has now.
    func catalog(file: StaticString = #filePath, line: UInt = #line) throws -> TestCatalog {
        let number = Int.random(in: 1_000_000...9_999_999)
        let answers = asked.deletingLastPathComponent().appending(path: "answered")
        var answer: TestCatalog?

        try ask(#"{"ask":"list","id":\#(number)}"#)

        waitUntil("the agent says what it has", file: file, line: line) {
            let lines = (try? String(contentsOf: answers, encoding: .utf8))?.split(whereSeparator: \.isNewline) ?? []

            answer = lines.reversed().lazy
                .filter { $0.contains("\"id\":\(number)") }
                .compactMap { try? JSONDecoder().decode(TestCatalog.self, from: Data($0.utf8)) }
                .first { $0.id == number }

            return answer != nil
        }

        return try XCTUnwrap(answer)
    }

    /// Closes everything another test left, and makes workspaces of these names, which run
    /// nothing, and then a folder with one in it.
    ///
    /// - Returns: The ids by name.
    func makeList(_ names: [String], folder: String, with inner: String) throws -> [String: String] {
        let old = try catalog().ids

        for id in old.workspaces {
            try ask(#"{"ask":"close","id":1,"workspace":"\#(id)"}"#)
        }

        for id in old.folders {
            try ask(#"{"ask":"close","id":1,"folder":"\#(id)"}"#)
        }

        let ids = Dictionary(uniqueKeysWithValues: (names + [folder, inner]).map { ($0, UUID().uuidString) })

        for (number, name) in names.enumerated() {
            try ask(#"{"ask":"create","id":1,"workspace":"\#(ids[name]!)","number":\#(number + 1),"name":"\#(name)"}"#)
        }

        try ask(#"{"ask":"create","id":1,"folder":"\#(ids[folder]!)","name":"\#(folder)"}"#)
        try ask(#"{"ask":"create","id":1,"workspace":"\#(ids[inner]!)","number":\#(names.count + 1),"name":"\#(inner)","folder":"\#(ids[folder]!)"}"#)

        return ids
    }

    // MARK: Under a drag

    /// Something that happens while a row is dragged, as a drag holds the test's thread.
    enum Event: Sendable {
        case network(String)
        case ask(String)
    }

    /// Has things happen one after the other, each so many seconds after the one before.
    ///
    /// - Returns: What is signalled once the last did.
    func later(_ events: [(after: TimeInterval, event: Event)]) -> DispatchSemaphore {
        let done = DispatchSemaphore(value: 0)
        let asked = asked
        let word = network.appending(path: "do")

        DispatchQueue.global().async {
            for (seconds, event) in events {
                Thread.sleep(forTimeInterval: seconds)

                switch event {
                case .network(let text):
                    try? text.write(to: word, atomically: true, encoding: .utf8)

                    // Done once the network took the file away.
                    for _ in 0..<100 where FileManager.default.fileExists(atPath: word.path) {
                        Thread.sleep(forTimeInterval: 0.02)
                    }

                case .ask(let request):
                    try? Self.write(request, to: asked)
                }
            }

            done.signal()
        }

        return done
    }

    // MARK: Waiting

    /// A name for a file that no test before wrote.
    func newName(_ word: String) -> String {
        "\(word)-\(UUID().uuidString.prefix(8).lowercased())"
    }

    /// Waits until something is so, which is looked at several times a second.
    func waitUntil(
        _ what: String,
        within seconds: TimeInterval = 30,
        file: StaticString = #filePath,
        line: UInt = #line,
        _ isSo: () -> Bool
    ) {
        let end = Date.now + seconds

        while !isSo() {
            guard Date.now < end else {
                XCTFail("not in \(Int(seconds)) s: \(what)", file: file, line: line)

                return
            }

            RunLoop.current.run(until: .now + 0.1)
        }
    }
}
