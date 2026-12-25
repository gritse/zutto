//
//  TabSession.swift
//  ZuttoEngine
//

internal import Foundation
package import ZuttoClient
package import ZuttoProtocol

/// The session of one attach, as the terminal's library is handed it: the client
/// that speaks to the session, behind the one place everything typed goes through.
///
/// Whatever is typed, on the system's keyboard, a hardware one or a screen's own
/// buttons, ends in the view, which hands it to its shell, which writes it here
/// (`write`). It is sent only while this attach takes input: the tab is attached, the
/// app is in front and the machine's link is not in doubt. Otherwise it is refused,
/// counted, and dropped: nothing is kept for later, when it would answer another
/// question than the one it was typed at.
///
/// What the view answers by itself, as a report of the focus, is no typing
/// (`answer`): it is sent or dropped without a word. So is what a tap or a drag
/// reports to a program that reads the mouse, which the terminal says in its own
/// words: dropped while the attach takes no input, and not counted.
///
/// It also keeps whether anything was typed that the session printed nothing after,
/// which is in doubt when the connection goes.
package final class TabSession: ShellRelaying {
    /// The number of its attach.
    let number: Int

    private let client: any ShellRelaying

    /// Whether what is typed is sent now.
    var takesInput = false

    /// Called for each key or text that was refused.
    var onRefused: () -> Void = {}

    /// What was sent and not followed by anything the session printed.
    private(set) var unconfirmed: DoubtfulInput?

    init(attach number: Int, client: any ShellRelaying) {
        self.number = number
        self.client = client
    }

    /// What a tab's terminal is called for whoever has the screen read out, in the
    /// app's language.
    package static var label: String {
        String(localized: .engine("Terminal"))
    }

    /// What the terminal says when this session is lost, in the app's language.
    package var lossWords: String {
        guard let loss = client.loss else {
            return ""
        }

        return String(localized: TerminalCover.words(of: loss))
    }

    /// Sends what the view answers by itself, while the attach takes input, and
    /// drops it otherwise. It is no typing: nothing is counted or put in doubt.
    package func answer(_ bytes: ArraySlice<UInt8>) {
        guard takesInput else {
            return
        }

        client.write(bytes)
    }

    /// A message is handed over, which the view writes next: it is what is in
    /// doubt until the session prints something.
    func sending(_ text: String) {
        unconfirmed = .message(text)
    }

    // MARK: ShellRelaying

    package var outputs: AsyncStream<RelayOutput> {
        client.outputs
    }

    package var isRunning: Bool {
        client.isRunning
    }

    package var processes: ShellProcesses? {
        client.processes
    }

    package var loss: SessionLoss? {
        client.loss
    }

    package var isOnThisMac: Bool {
        false
    }

    package var reconnectsWhenLost: Bool {
        client.reconnectsWhenLost
    }

    /// The phone starts no shell: a session's holder does.
    package func start(_ start: ShellStart) {}

    package func write(_ bytes: ArraySlice<UInt8>) {
        // A key that made no bytes, as `ctrl` with a letter that has no control
        // character, is nothing typed: nothing is sent, counted or put in doubt.
        guard !bytes.isEmpty else {
            return
        }

        guard takesInput else {
            onRefused()

            return
        }

        if unconfirmed == nil {
            unconfirmed = .keys
        }

        client.write(bytes)
    }

    package func resize(to size: TerminalSize) {
        client.resize(to: size)
    }

    package func restyle(_ colors: WindowColors, ifChanged: Bool) {
        client.restyle(colors, ifChanged: ifChanged)
    }

    package func attach() {
        client.attach()
    }

    package func detach() {
        client.detach()
    }

    package func show(_ bytes: [UInt8]) {
        client.show(bytes)
    }

    package func clearProgramStatus() {
        client.clearProgramStatus()
    }

    /// The session printed, and the view showed it: what was typed before arrived.
    package func giveBack(_ bytes: Int) {
        unconfirmed = nil
        client.giveBack(bytes)
    }

    /// The phone ends no session: closing a tab is asked of its agent.
    package func terminate() {}

    package func close() {
        takesInput = false
        client.close()
    }

    /// What was in doubt was told, or arrived after all.
    func confirm() {
        unconfirmed = nil
    }
}
