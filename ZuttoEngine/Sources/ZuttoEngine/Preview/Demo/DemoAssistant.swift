//
//  DemoAssistant.swift
//  ZuttoEngine
//

internal import ZuttoClient

/// An assistant in a tab of the demo: it takes a message, works for a few seconds, and answers. It
/// looks like nobody's product, and says that it is made up.
final class DemoAssistant: PlayedProgram {
    nonisolated struct Said: Sendable {
        enum Who: String, Sendable {
            case you = "You"
            case assistant = "Assistant"
        }

        let who: Who
        let text: String

        static func you(_ text: String) -> Said {
            Said(who: .you, text: text)
        }

        static func assistant(_ text: String) -> Said {
            Said(who: .assistant, text: text)
        }
    }

    var onChange: () -> Void = {}

    /// How long it works before it says what it does, and again before it answers.
    static let pause = Duration.seconds(3)

    private let timing: any RetryTiming

    /// Told what it reports of itself, as a program tells its terminal.
    private let report: (TabSignal) -> Void

    private var said: [Said]
    private var line = DemoLine()

    /// How many pictures and files came with the message it works on.
    private var received = (pictures: 0, files: 0)

    /// The messages that came while it worked.
    private var waiting: [String] = []

    private var working: Task<Void, Never>?
    private var answers = 0

    init(said: [Said], timing: any RetryTiming, report: @escaping (TabSignal) -> Void) {
        self.said = said
        self.timing = timing
        self.report = report
        line.showsFiles = true
    }

    isolated deinit {
        working?.cancel()
    }

    func type(_ bytes: ArraySlice<UInt8>) {
        for entry in line.type(bytes) {
            switch entry {
            case .interrupt:
                stop()

            case .line(let text):
                let message = text.split(whereSeparator: \.isWhitespace).joined(separator: " ")

                if !message.isEmpty {
                    take(message)
                }
            }
        }
    }

    // MARK: What it does

    private func take(_ message: String) {
        guard working == nil else {
            waiting.append(message)

            return
        }

        said.append(.you(message))
        received = (message.ranges(of: DemoLine.picture).count, message.ranges(of: DemoLine.file).count)
        report(.working)

        working = Task { [weak self, timing] in
            guard (try? await timing.sleep(for: Self.pause)) != nil else {
                return
            }

            self?.say("I'm looking at the files in this folder.")

            guard (try? await timing.sleep(for: Self.pause)) != nil else {
                return
            }

            self?.finish()
        }
    }

    private func say(_ text: String) {
        said.append(.assistant(text))
        onChange()
    }

    private func finish() {
        working = nil
        answers += 1

        if waiting.isEmpty {
            report(.finished)
        }

        say(
            thanks + (answers == 1
                ? "This assistant is part of the demo, so nothing was changed. On a machine of yours, the program you run there answers here."
                : "In the demo every message gets this answer.")
        )

        if !waiting.isEmpty {
            take(waiting.removeFirst())
            onChange()
        }
    }

    private var thanks: String {
        let came = [(received.pictures, "picture"), (received.files, "file")]
            .filter { $0.0 > 0 }
            .map { "\($0.0) \($0.1)" + ($0.0 == 1 ? "" : "s") }

        return "Done. " + (came.isEmpty ? "" : "I got " + came.joined(separator: " and ") + ". ")
    }

    private func stop() {
        guard let working else {
            return
        }

        working.cancel()
        self.working = nil
        waiting = []
        said.append(.assistant("Stopped."))
        report(.idle)
    }

    // MARK: What it shows

    func drawn(cols: Int, rows count: Int) -> [UInt8] {
        var rows: [DemoRow] = [DemoRow("Demo assistant", "1"), DemoRow("Made up. It answers every message.", "2"), ""]

        for said in said {
            rows.append(DemoRow(said.who.rawValue, said.who == .you ? "1;34" : "1;32"))
            rows += Self.lines(of: said.text, cols: cols).map { DemoRow($0) }
            rows.append("")
        }

        if working != nil {
            rows += [DemoRow("Working…", "2"), ""]
        }

        return DemoRow.screen(rows + [DemoRow("Message: ", "2") + DemoRow(line.text)])
    }

    /// A text in lines of whole words. A word that is longer than a line is left to the terminal.
    nonisolated static func lines(of text: String, cols: Int) -> [String] {
        var lines: [String] = []

        for word in text.split(separator: " ") {
            if let last = lines.last, last.count + 1 + word.count <= cols {
                lines[lines.count - 1] = last + " " + word
            } else {
                lines.append(String(word))
            }
        }

        return lines
    }
}
