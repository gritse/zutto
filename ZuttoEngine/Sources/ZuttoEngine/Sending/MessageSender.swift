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
/// Nobody looks whether each was taken: the person sees that in the conversation.
///
/// As what is typed, none of it goes through the state. What becomes of a message is told
/// as a value (`onChange`), at most one message for a tab at a time.
final class MessageSender {
    /// Receives where a message is, or `nil` for one that was stopped.
    var onChange: (Message, MessageSending?) -> Void = { _, _ in }

    /// Called when a message sets out.
    var onBegin: (Message) -> Void = { _ in }

    /// Whether Claude Code runs in a tab, as its machine says it.
    var runsClaudeCode: (WorkspaceTab.ID) -> Bool = { _ in false }

    /// What Claude Code needs to take a path for a picture, as it was measured for the app
    /// for Android with up to ten of them: 200 ms was enough each time, also on a busy
    /// machine. The rest is for a phone's network, on which two pastes can arrive closer
    /// together than they left.
    static let pause = Duration.milliseconds(300)

    private struct Sending {
        let message: Message
        let task: Task<Void, Never>
        var isPasting = false
    }

    private let connections: PhoneConnections
    private let tabs: TabHandler
    private let timing: any RetryTiming

    private var sendings: [WorkspaceTab.ID: Sending] = [:]

    init(connections: PhoneConnections, tabs: TabHandler, timing: any RetryTiming) {
        self.connections = connections
        self.tabs = tabs
        self.timing = timing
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

        sendings[tab]?.isPasting = true
        onChange(message, .pasting)

        let isClaudeCode = runsClaudeCode(tab)
        let parts = Self.parts(of: message.text, with: kept.map { ($0.path, $0.file.isPicture) }, forClaudeCode: isClaudeCode)

        for (index, part) in parts.enumerated() {
            guard paste(part, of: message) else {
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

        let isPressed = tabs.send(to: tab) { session, shell in
            session.sending(message.id) {
                shell.press(.enter, with: [])
            }
        }

        return isPressed ? .sent(pressedReturn: true) : .failed(SendingFailure(.cutShort))
    }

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
