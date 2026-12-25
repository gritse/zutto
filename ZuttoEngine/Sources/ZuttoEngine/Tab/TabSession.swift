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
/// It also keeps when a message was sent and when a key was last typed, each with
/// whether the session printed after it: what may not have arrived when the
/// connection goes (`unsettled`). The two are settled apart, each by its own
/// moment, so that keys typed on and on do not keep an old message in doubt.
package final class TabSession: ShellRelaying {
    /// The number of its attach.
    let number: Int

    private let client: any ShellRelaying

    /// Whether what is typed is sent now.
    var takesInput = false

    /// Called for each key or text that was refused.
    var onRefused: () -> Void = {}

    /// Something that was typed and has not arrived for sure: when, and whether the
    /// session printed anything after it.
    private struct Typed {
        let at: ContinuousClock.Instant
        var hasPrintedSince = false
    }

    /// After how long a print is the answer to what was typed, and after how long a
    /// link that stopped carrying would have been found out.
    private let answerTime: Duration
    private let foundOutTime: Duration
    private let now: () -> ContinuousClock.Instant

    /// The message that was sent last, and the key that was typed last, each while
    /// it is not settled by a print that came a while after it.
    private var message: (text: String, typed: Typed)?
    private var keys: Typed?

    /// Whether a message is being handed over: what is written meanwhile is the
    /// message's own, with its Return, and no key.
    private var isHandingOverAMessage = false

    /// - Parameters:
    ///   - proof: How long a link that is doubted has to prove itself, as the
    ///     machines' connections were given it.
    ///   - now: The moment, by the engine's own time.
    init(
        attach number: Int,
        client: any ShellRelaying,
        times: TabTimes = TabTimes(),
        proof: Duration = ConnectionTimes().proof,
        now: @escaping () -> ContinuousClock.Instant = { .now }
    ) {
        self.number = number
        self.client = client
        self.now = now
        answerTime = times.answer
        foundOutTime = times.foundOut(proof: proof)
    }

    /// What was sent and not followed by anything the session printed.
    var unconfirmed: DoubtfulInput? {
        if let message, !message.typed.hasPrintedSince {
            return .message(message.text)
        }

        if let keys, !keys.hasPrintedSince {
            return .keys
        }

        return nil
    }

    /// What may not have arrived when the tab's connection ends without the machine's
    /// word: what the session printed nothing after, and also what it printed
    /// something after too soon for that to be its answer (`TabTimes.answer`), until
    /// a link that stopped carrying would have been found out
    /// (`TabTimes.foundOut`). The machine's word of how the attach ended settles
    /// either, so on a network that works nobody is told anything.
    ///
    /// A message is told only while it is unsettled itself, by its own moment, and
    /// keys otherwise: a message that was answered long ago does not go back into
    /// the box for the keys that came after it.
    var unsettled: DoubtfulInput? {
        if let message, isUnsettled(message.typed) {
            return .message(message.text)
        }

        if let keys, isUnsettled(keys) {
            return .keys
        }

        return nil
    }

    private func isUnsettled(_ typed: Typed) -> Bool {
        !typed.hasPrintedSince || now() - typed.at < foundOutTime
    }

    /// The session printed: what was typed at least `TabTimes.answer` before is
    /// settled, which is `nil`, and what was typed sooner has a print after it.
    private func printed(after typed: Typed) -> Typed? {
        guard now() - typed.at < answerTime else {
            return nil
        }

        var typed = typed

        typed.hasPrintedSince = true

        return typed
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

    /// Hands a message over: what the view writes meanwhile is the message, with its
    /// Return, and it is what is in doubt until the session's answer settles it.
    func sending(_ text: String, _ handOver: () -> Void) {
        message = (text, Typed(at: now()))
        isHandingOverAMessage = true
        handOver()
        isHandingOverAMessage = false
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

        // A key has a moment of its own: it neither counts a message's time anew
        // nor takes back that the session printed after the message.
        if !isHandingOverAMessage {
            keys = Typed(at: now())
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

    /// The session printed, and the view showed it. What was typed a while before
    /// arrived; what was typed a moment before may not be what it answers.
    package func giveBack(_ bytes: Int) {
        if let sent = message {
            message = printed(after: sent.typed).map { (text: sent.text, typed: $0) }
        }

        keys = keys.flatMap(printed(after:))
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
        message = nil
        keys = nil
    }
}
