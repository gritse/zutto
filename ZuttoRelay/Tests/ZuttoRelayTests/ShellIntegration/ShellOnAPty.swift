//
//  ShellOnAPty.swift
//  ZuttoTests
//

import Testing
@testable import ZuttoRelay
@testable import ZuttoRelayTestSupport

/// A real shell on a pty, as a session holds one: started as a login shell, typed
/// into, and read through the session side, which says the titles it set. It is the
/// test process's child, and is ended when the test is done, also when it failed.
///
/// The session side tells one title for each read of the shell's output, the last in
/// it. A command that is over at once may have its title and the prompt's in one
/// read, and is then never told: a test that is about a command's title types one
/// that waits for the end of its input, `cat`, waits for the title, and ends the
/// input (`endInput`). By then the shell has given the terminal back to its line
/// discipline, which keeps the end of the input for the command.
@MainActor
final class ShellOnAPty {
    /// How long a test waits for a shell: one that starts while every core is busy
    /// takes seconds to show its prompt.
    static let patience = Duration.seconds(60)

    private let session = RelaySession()

    /// What the session side said of the shell.
    let seen: SeenOutputs

    private init(executable: String, environment: [String], name: String, directory: String) {
        // What the shell printed counts as shown at once: a test may paste more
        // than a session lets wait for its window.
        seen = SeenOutputs(session.outputs) { [session] read in
            session.giveBack(read)
        }

        session.resize(to: .sample)
        session.start(executable: executable, environment: environment, name: name, directory: directory)
    }

    /// Starts the shell with its script to read, waits for the title of its first
    /// prompt, runs the test, and ends the shell.
    ///
    /// - Parameters:
    ///   - integrated: Whether the shell reads its script. One started plainly, to
    ///     compare the other with, sets no title that could be waited for: what a
    ///     test types is read once the shell is at its prompt.
    ///   - waitsForATitle: Whether the first prompt's title is waited for. A test of
    ///     a shell that is to set none says no.
    static func run(
        _ shell: RealShell,
        in home: ShellHome,
        integrated: Bool = true,
        waitsForATitle: Bool = true,
        own: [String: String] = [:],
        _ body: (ShellOnAPty) async throws -> Void
    ) async throws {
        let variables = home.variables(for: shell, integrated: integrated, own: own)

        let start = ShellStart(
            executable: shell.path,
            environment: variables.sorted { $0.key < $1.key }.map { "\($0.key)=\($0.value)" },
            name: shell.loginName,
            directory: home.path
        )

        try await run(start, waitsForATitle: integrated && waitsForATitle, body)
    }

    /// Starts a shell as a holder would (`HolderShell.start`), waits for the title of
    /// its first prompt, runs the test, and ends the shell.
    static func run(
        _ start: ShellStart,
        waitsForATitle: Bool = true,
        _ body: (ShellOnAPty) async throws -> Void
    ) async throws {
        let started = ShellOnAPty(
            executable: try #require(start.executable),
            environment: try #require(start.environment),
            name: try #require(start.name),
            directory: try #require(start.directory)
        )

        if waitsForATitle {
            await started.waitForTitles(1)
        }

        do {
            try await body(started)
        } catch {
            await started.end()

            throw error
        }

        await started.end()
    }

    /// The titles the shell set so far, as the session side told them.
    var titles: [String] {
        seen.titles
    }

    /// The titles that are a command's or the person's own: all but ours at the prompt.
    var titlesThatSaySomething: [String] {
        seen.titles.filter { !$0.isEmpty }
    }

    /// The title the terminal has now.
    var title: String? {
        seen.titles.last
    }

    /// Types a line and Return.
    func type(_ line: String) {
        session.write(Array((line + "\r").utf8)[...])
    }

    /// Ends the input of the command that reads it, as Control-D does.
    func endInput() {
        session.write([0x04])
    }

    /// Waits until the terminal's title is this one.
    func waitForTitle(_ title: String) async {
        await waitUntil(timeout: Self.patience) { self.seen.titles.last == title }
    }

    /// Waits until the shell set this many titles in all.
    func waitForTitles(_ count: Int) async {
        await waitUntil(timeout: Self.patience) { self.seen.titles.count >= count }
    }

    /// Waits until the shell ended by itself.
    func waitForItsEnd() async {
        await waitUntil(timeout: Self.patience) { self.seen.exit != nil }
    }

    private func end() async {
        session.terminate()

        await waitUntil(timeout: .seconds(10)) { self.seen.exit != nil }

        session.close()
    }
}
