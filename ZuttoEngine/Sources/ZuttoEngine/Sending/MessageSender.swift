//
//  MessageSender.swift
//  ZuttoEngine
//

internal import Foundation
internal import ZuttoClient
internal import ZuttoProtocol

/// Sends messages with files: keeps the files on the tab's machine (`FileUpload`), and
/// then types the message through the open tab's terminal, as everything typed goes.
///
/// Claude Code makes a picture of a path that is a paste of its own, and takes a moment for
/// that: a Return that comes sooner sends the message without the picture. So it gets one
/// after the other, then the words, and then Return, each a pause after the one before.
/// Nobody looks whether each was taken: the person sees that in the conversation. Whether it
/// still runs is asked again before each, as a shell that has the tab back would run the words;
/// where it ended before the first, nothing is pasted at all.
///
/// A tab that takes no input for a moment, as while its connection proves itself, is waited for
/// (`inputLimit`): the files are there, and would have to go once more.
///
/// As what is typed, none of it goes through the state. What becomes of a message is told
/// as a value (`onChange`), at most one message for a tab at a time.
final class MessageSender {
    /// Receives where a message is, or `nil` for one that was stopped.
    var onChange: (Message, MessageSending?) -> Void = { _, _ in }

    /// Called when a message sets out.
    var onBegin: (Message) -> Void = { _ in }

    /// Whether what is typed into a tab reaches Claude Code, as far as its machine says it, or the demo's assistant,
    /// which is typed to in the same way.
    var runsClaudeCode: (WorkspaceTab.ID) -> Bool = { _ in false }

    /// What Claude Code needs to take a path for a picture, as it was measured for the app
    /// for Android with up to ten of them: 200 ms was enough each time, also on a busy
    /// machine. The rest is for a phone's network, on which two pastes can arrive closer
    /// together than they left.
    static let pause = Duration.milliseconds(300)

    /// How long a tab that takes no input is waited for: longer than a connection has to prove
    /// itself.
    static let inputLimit = Duration.seconds(5)

    private struct Sending {
        let message: Message
        let task: Task<Void, Never>
        var isPasting = false
    }

    private let connections: PhoneConnections
    private let tabs: TabHandler
    private let timing: any RetryTiming

    private var sendings: [WorkspaceTab.ID: Sending] = [:]

    /// The messages that wait until their tab takes input.
    private var waiting: [Message.ID: CheckedContinuation<Void, Never>] = [:]

    init(connections: PhoneConnections, tabs: TabHandler, timing: any RetryTiming) {
        self.connections = connections
        self.tabs = tabs
        self.timing = timing

        tabs.onInputTaker = { [weak self] in
            self?.inputTakerChanged()
        }
    }

    /// - Returns: Whether it is on its way: not while another one of its tab is.
    func send(_ message: Message) -> Bool {
        guard sendings[message.tab] == nil else {
            return false
        }

        onBegin(message)
        onChange(message, .uploading(file: 0, of: message.files.count, part: 0))

        let task = Task {
            let end = await run(message)

            guard isOnItsWay(message) else {
                return
            }

            sendings[message.tab] = nil
            onChange(message, end)
        }

        sendings[message.tab] = Sending(message: message, task: task)

        return true
    }

    /// Whether this very message is the one that its tab is sent.
    private func isOnItsWay(_ message: Message) -> Bool {
        sendings[message.tab]?.message.id == message.id
    }

    /// Stops the message of a tab while its files are on their way.
    func stop(_ tab: WorkspaceTab.ID) {
        guard let sending = sendings[tab], !sending.isPasting else {
            return
        }

        sendings[tab] = nil
        sending.task.cancel()
        onChange(sending.message, nil)
    }

    /// Ends everything, as the store goes.
    func stop() {
        for sending in sendings.values {
            sending.task.cancel()
        }

        sendings = [:]
    }

    /// One message, to its end.
    private func run(_ message: Message) async -> MessageSending {
        let tab = message.tab
        let files = message.files
        let isForClaudeCode = runsClaudeCode(tab)

        guard let way = connections.asker(for: tab.machine) else {
            return .failed(SendingFailure(.notConnected))
        }

        let upload = FileUpload(way: way, timing: timing)
        var kept: [(file: MessageAttachment, path: String)] = []

        for (index, file) in files.enumerated() {
            let result = await upload.keep(file) { part in
                if isOnItsWay(message) {
                    onChange(message, .uploading(file: index, of: files.count, part: part))
                }
            }

            switch result {
            case .success(let path):
                kept.append((file, path))

            case .failure(let failure):
                upload.remove(kept.map(\.path))

                return .failed(failure)
            }

            if Task.isCancelled {
                upload.remove(kept.map(\.path))

                return .failed(SendingFailure(.lost))
            }
        }

        // Until something is pasted it can be stopped.
        guard let attach = await attachTakingInput(for: message) else {
            upload.remove(kept.map(\.path))

            return .failed(SendingFailure(Task.isCancelled ? .lost : .tabNotOpen))
        }

        let isClaudeCode = runsClaudeCode(tab)

        // It ended while the files went. What was meant for it is none of its shell's.
        guard isClaudeCode || !isForClaudeCode else {
            upload.remove(kept.map(\.path))

            return .failed(SendingFailure(.claudeCodeGone))
        }

        sendings[tab]?.isPasting = true
        onChange(message, .pasting)

        let parts = Self.parts(of: message.text, with: kept.map { ($0.path, $0.file.isPicture) }, forClaudeCode: isClaudeCode)

        for (index, part) in parts.enumerated() {
            guard await isStillThere(isClaudeCode, for: message, in: attach), paste(part, of: message) else {
                guard index > 0 else {
                    upload.remove(kept.map(\.path))

                    return .failed(SendingFailure(.tabNotOpen))
                }

                return .failed(SendingFailure(.cutShort))
            }

            if isClaudeCode {
                try? await timing.sleep(for: Self.pause)
            }
        }

        guard isClaudeCode else {
            return .sent(pressedReturn: false)
        }

        // Without words the last picture has their pause as well: the Return must not come
        // before it.
        if kept.last?.file.isPicture == true, parts.count == kept.count {
            try? await timing.sleep(for: Self.pause)
        }

        guard await isStillThere(true, for: message, in: attach) else {
            return .failed(SendingFailure(.cutShort))
        }

        let isPressed = tabs.send(to: tab) { session, shell in
            session.sending(message.id) {
                shell.press(.enter, with: [])
            }
        }

        return isPressed ? .sent(pressedReturn: true) : .failed(SendingFailure(.cutShort))
    }

    /// Whether the next part goes where the ones before went: into the same attach, which takes
    /// input again after a moment without, and to Claude Code when it began there. An attach that
    /// is over is not waited for.
    private func isStillThere(_ isClaudeCode: Bool, for message: Message, in attach: Int) async -> Bool {
        guard let there = tabs.attaches[attach], !there.isLetGo, there.session.loss == nil else {
            return false
        }

        return await attachTakingInput(for: message) == attach && (!isClaudeCode || runsClaudeCode(message.tab))
    }

    // MARK: Waiting for the tab

    /// The attach of a message's tab that takes input, at once or within the limit; `nil`: none
    /// did, or the message was stopped.
    private func attachTakingInput(for message: Message) async -> Int? {
        let end = timing.now + Self.inputLimit

        while !Task.isCancelled {
            if let attach = tabs.attachTakingInput(in: message.tab) {
                return attach
            }

            let left = end - timing.now

            guard left > .zero else {
                return nil
            }

            await inputTaker(for: message, within: left)
        }

        return nil
    }

    /// Waits until the message's tab takes input, the time is over or the message is stopped.
    private func inputTaker(for message: Message, within limit: Duration) async {
        let waitingEnds = Task { [timing] in
            if (try? await timing.sleep(for: limit)) != nil {
                goOn(message.id)
            }
        }

        await withTaskCancellationHandler {
            await withCheckedContinuation { waiting in
                if Task.isCancelled {
                    waiting.resume()
                } else {
                    self.waiting[message.id] = waiting
                }
            }
        } onCancel: {
            Task { @MainActor in
                goOn(message.id)
            }
        }

        waitingEnds.cancel()
    }

    /// Another attach takes input, or none.
    private func inputTakerChanged() {
        for sending in sendings.values where tabs.attachTakingInput(in: sending.message.tab) != nil {
            goOn(sending.message.id)
        }
    }

    private func goOn(_ id: Message.ID) {
        waiting.removeValue(forKey: id)?.resume()
    }

    // MARK: What is pasted

    private func paste(_ part: String, of message: Message) -> Bool {
        tabs.send(to: message.tab) { session, shell in
            tabs.terminal(message.tab)?.heldModifiers = []

            session.sending(message.id) {
                shell.paste(part)
            }
        }
    }

    /// What is pasted for a message, in order: for Claude Code each picture by itself, then
    /// the other files with the words; for any other program all of it at once.
    nonisolated static func parts(of text: String, with files: [(path: String, isPicture: Bool)], forClaudeCode isClaudeCode: Bool) -> [String] {
        let words = text.trimmingCharacters(in: .whitespacesAndNewlines)

        guard isClaudeCode else {
            return [(files.map { word($0.path) } + (words.isEmpty ? [] : [words])).joined(separator: " ")]
        }

        let pictures = files.filter(\.isPicture).map { word($0.path) }
        let rest = files.filter { !$0.isPicture }.map { word($0.path) } + (words.isEmpty ? [] : [words])

        guard !rest.isEmpty else {
            return pictures
        }

        return pictures + [(pictures.isEmpty ? "" : " ") + rest.joined(separator: " ")]
    }

    /// A path as one word for whatever reads it: bare when it can be, as a machine's own
    /// names always are, and in quotes otherwise.
    private nonisolated static func word(_ path: String) -> String {
        let isPlain = path.unicodeScalars.allSatisfy { scalar in
            scalar.isASCII && (scalar.properties.isAlphabetic || ("0"..."9").contains(scalar) || "/._-+@%:,=".unicodeScalars.contains(scalar))
        }

        return isPlain ? path : path.shellQuoted
    }
}
