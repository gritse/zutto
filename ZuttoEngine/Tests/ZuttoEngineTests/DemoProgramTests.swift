//
//  DemoProgramTests.swift
//  ZuttoEngineTests
//

import Foundation
import Testing
@testable import ZuttoEngine

/// What answers in the tabs of the app's demo, by itself.
@MainActor
struct DemoProgramTests {
    private static let place = DemoShell.Place(machine: "linux-server", user: "kim", home: "/home/kim", directory: "/home/kim/storefront")

    // MARK: The line

    @Test(arguments: [
        ("ls\r", [DemoLine.Entry.line("ls")], ""),
        ("lss\u{7F}\r", [.line("ls")], ""),
        ("make\u{15}ls\r", [.line("ls")], ""),
        ("sleep 9\u{03}", [.interrupt], ""),
        ("l\u{1B}[A\u{1B}OBs\u{1B}[1;5C", [], "ls"),
        ("żółw 🐢🐢\u{7F}", [], "żółw 🐢"),
        ("\r", [.line("")], ""),
        ("ls\rpwd\r", [.line("ls"), .line("pwd")], ""),
        ("\u{1B}[200~two\rlines\u{1B}[201~\r", [.line("two lines")], ""),
    ])
    func whatIsTypedIsRead(_ typed: String, entries: [DemoLine.Entry], left: String) {
        var line = DemoLine()

        #expect(line.type(ArraySlice(typed.utf8)) == entries)
        #expect(line.text == left)
    }

    // MARK: The shell

    @Test(arguments: [
        ("ls", ["docs  src  README.md  package.json"]),
        ("pwd", ["/home/kim/storefront"]),
        ("  pwd ", ["/home/kim/storefront"]),
        ("", []),
        ("rm -rf /", ["rm -rf /: not part of the demo. Try help."]),
        ("ls -la", ["ls -la: not part of the demo. Try help."]),
    ])
    func theShellAnswers(_ command: String, with answer: [String]) {
        let shell = DemoShell(at: Self.place, rows: [])
        let prompt = "kim@linux-server:~/storefront $ "

        shell.type(ArraySlice((command + "\r").utf8))

        let lines = Array(shell.lines.dropFirst())
        let expected = [prompt + command] + answer + [prompt]

        #expect(lines == expected)
    }

    @Test func theShellSaysTheTimeAsDateDoes() {
        let shell = DemoShell(at: Self.place, rows: [], now: { Date(timeIntervalSince1970: 1_800_000_000) })

        shell.type(ArraySlice("date\r".utf8))
        #expect(shell.lines.contains { $0.wholeMatch(of: #/[A-Z][a-z]{2} Jan 1[45] \d\d:\d\d:\d\d [^ ]+ 2027/#) != nil })
    }

    @Test func helpNamesEveryCommandThatIsAnswered() {
        for command in ["help", "ls", "pwd", "date", "git status"] {
            let shell = DemoShell(at: Self.place, rows: [])

            shell.type(ArraySlice("help\r".utf8))
            #expect(shell.lines.contains { $0.hasPrefix("  \(command)  ") }, "\(command)")

            shell.type(ArraySlice("\(command)\r".utf8))
            #expect(!shell.text.contains("not part of the demo"), "\(command)")
        }
    }

    @Test func gitStatusSaysWhatTheFolderIs() {
        func status(in directory: String) -> String {
            let shell = DemoShell(at: .init(machine: "m", user: "kim", home: "/home/kim", directory: directory), rows: [])

            shell.type(ArraySlice("git status\r".utf8))

            return shell.text
        }

        #expect(status(in: "/home/kim/storefront").contains("modified:   src/cart/checkout.ts"))
        #expect(status(in: "/home/kim/infra").contains("nothing to commit"))
        #expect(status(in: "/home/kim").contains("not a git repository"))
    }

    @Test func aProgramInFrontReadsNothingAndEndsWithControlC() {
        var ends = 0
        let shell = DemoShell(at: Self.place, rows: ["Waiting for changes."], isRunning: true, onInterrupt: { ends += 1 })

        // What is typed shows all the same: a tab where nothing happens looks broken.
        shell.type(ArraySlice("ls".utf8))
        #expect(shell.lines == ["Waiting for changes.", "ls"])
        shell.type([0x0D])

        let answered = ["Waiting for changes.", "ls", "This program takes no input. Control-C ends it."]

        #expect(shell.lines == answered + [""])

        shell.type([0x03])
        #expect(ends == 1)
        #expect(shell.lines == answered + ["^C", "kim@linux-server:~/storefront $ "])

        shell.type([0x03])
        #expect(ends == 1)
    }

    /// On an iPhone upright a terminal has fifty columns, and it breaks a line anywhere.
    @Test func whatTheShellSaysFitsAnIPhone() {
        let shell = DemoShell(at: Self.place, rows: [])

        shell.type(ArraySlice("help\rmake\rgit status\r".utf8))
        #expect(shell.lines.allSatisfy { $0.count <= 50 }, "\(shell.lines.filter { $0.count > 50 })")
    }

    // MARK: The assistant

    @Test func theAssistantWorksAndThenAnswers() async {
        let timing = PlayedTiming()
        var reported: [TabSignal] = []
        var changes = 0
        let assistant = DemoAssistant(said: [], timing: timing) { reported.append($0) }

        assistant.onChange = { changes += 1 }
        assistant.type(ArraySlice("fix it\r".utf8))

        #expect(reported == [.working])
        #expect(assistant.lines.contains("Working…"))

        // Another one waits for its turn.
        assistant.type(ArraySlice("and test it\r".utf8))
        #expect(!assistant.text.contains("and test it"))

        for count in 1...4 {
            #expect(await eventually { timing.waits == count })
            timing.pass(DemoAssistant.pause)
        }

        #expect(await eventually { reported == [.working, .working, .finished] })
        #expect(changes >= 4)
        #expect(!assistant.lines.contains("Working…"))
        #expect(assistant.lines.filter { $0 == "You" }.count == 2)
        #expect(assistant.text.contains("This assistant is part of the demo"))
    }

    /// As the app types a message with a picture and a file: the picture by itself, the other with the words.
    @Test func theAssistantTakesPicturesAndFiles() async {
        let timing = PlayedTiming()
        let assistant = DemoAssistant(said: [], timing: timing) { _ in }

        func paste(_ text: String) {
            assistant.type(ArraySlice("\u{1B}[200~\(text)\u{1B}[201~".utf8))
        }

        paste("/run/user/1000/zutto-images/image-1.png")
        paste("/run/user/1000/zutto-images/image-2.jpg")
        paste("/run/user/1000/zutto-images/image-3.pdf what is this?")
        #expect(assistant.lines.last == "Message: [Picture] [Picture] [File] what is this? ")

        assistant.type([0x0D])

        for count in 1...2 {
            #expect(await eventually { timing.waits == count })
            timing.pass(DemoAssistant.pause)
        }

        #expect(await eventually { assistant.text.contains("I got 2 pictures and 1 file. This assistant is part of the demo") })
        #expect(!assistant.text.contains("zutto-images"))
    }

    @Test func theAssistantIsStopped() async {
        let timing = PlayedTiming()
        var reported: [TabSignal] = []
        let assistant = DemoAssistant(said: [], timing: timing) { reported.append($0) }

        assistant.type(ArraySlice("fix it\r".utf8))
        #expect(await eventually { timing.waits == 1 })
        assistant.type([0x03])
        timing.pass(.seconds(60))

        #expect(reported == [.working, .idle])
        #expect(assistant.lines.contains("Stopped."))
        #expect(!assistant.lines.contains("Working…"))
    }

    /// It breaks between words, in any grid.
    @Test(arguments: [80, 47, 20, 1])
    func whatIsSaidIsBrokenIntoLines(cols: Int) {
        let text = "The date is read once, when the app starts."
        let lines = DemoAssistant.lines(of: text, cols: cols)

        #expect(lines.joined(separator: " ") == text)
        #expect(lines.allSatisfy { $0.count <= cols || !$0.contains(" ") })
    }

    /// No product is imitated: App Review looks at exactly this.
    @Test func nothingInTheDemoNamesAProduct() throws {
        let world = try #require(ZuttoStore.demo().played)
        let shown = world.tabs.programs.values.map { $0.text }.joined(separator: "\n").lowercased()

        for name in ["claude", "anthropic", "codex", "gpt", "gemini", "copilot"] {
            #expect(!shown.contains(name))
        }
    }
}
