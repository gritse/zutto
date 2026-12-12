//
//  ClipboardHandler.swift
//  Zutto
//

import AppKit
import os

/// Reads and writes the clipboard for what a program in a tab asked, as the reducer
/// decided, and types a read's reply into the tab's shell, as typing goes: through
/// the view when it has one, to its session or shell otherwise.
///
/// A reply that comes after a wait is typed only while the program that asked still
/// has the terminal: not when the shell is back at its prompt, which would take the
/// reply as a command line, nor when another program took its place. Where that
/// cannot be told (`ssh` inside a tab shows `ssh` in front all along), it is typed.
final class ClipboardHandler {
    /// How long a tab's reads are refused without asking after the person denied one.
    static let usualRefusingTime = Duration.seconds(10)

    private let logger = Logger(subsystem: "com.secfolder.Zutto", category: "Clipboard")

    var onAction: (ClipboardAction) -> Void = { _ in }

    private let type: (String, WorkspaceTab.ID) -> Void
    private let focus: (WorkspaceTab.ID) -> Void
    private let foreground: (WorkspaceTab.ID) -> TerminalForeground?
    private let pasteboard: NSPasteboard
    private let refusingTime: Duration

    /// The quiet of each tab after a denied read.
    private var refusals: [WorkspaceTab.ID: Task<Void, Never>] = [:]

    /// - Parameters:
    ///   - type: Types text into a tab's shell, as keys would.
    ///   - focus: Gives the keyboard to a tab's terminal.
    ///   - foreground: What has a tab's terminal in its foreground, when known.
    ///   - pasteboard: The clipboard: the system's, or a test's own.
    ///   - refusingTime: How long reads are refused after one was denied.
    init(
        type: @escaping (String, WorkspaceTab.ID) -> Void,
        focus: @escaping (WorkspaceTab.ID) -> Void,
        foreground: @escaping (WorkspaceTab.ID) -> TerminalForeground?,
        pasteboard: NSPasteboard,
        refusingTime: Duration = usualRefusingTime
    ) {
        self.type = type
        self.focus = focus
        self.foreground = foreground
        self.pasteboard = pasteboard
        self.refusingTime = refusingTime
    }

    /// A program in the tab asked: what has the terminal now goes with it.
    func asked(_ ask: ClipboardAsk, in tab: WorkspaceTab.ID) {
        onAction(.asked(tab, ask, asker: foreground(tab)))
    }

    func execute(_ effect: ClipboardEffect) {
        switch effect {
        case .answer(let reader):
            send(text.map { ClipboardReply.with($0, selection: reader.selection) } ?? ClipboardReply.empty(selection: reader.selection), to: reader)

        case .reply(let reader, let text):
            send(ClipboardReply.with(text, selection: reader.selection), to: reader)

        case .refuse(let reader):
            send(ClipboardReply.empty(selection: reader.selection), to: reader)

        case .write(let text):
            pasteboard.clearContents()
            pasteboard.setString(text, forType: .string)

        case .look(let tab, let number):
            onAction(.looked(tab, number: number, text: text, isConcealed: isConcealed))

        case .focus(let tab):
            focus(tab)

        case .endRefusing(let tab, let number):
            refusals[tab]?.cancel()
            refusals[tab] = Task { [weak self, refusingTime] in
                try? await Task.sleep(for: refusingTime)

                guard !Task.isCancelled else {
                    return
                }

                self?.onAction(.refusingEnded(tab, number: number))
            }
        }
    }

    private func send(_ reply: String, to reader: ClipboardReader) {
        guard !reader.checksFirst || stillReads(reader) else {
            logger.notice("A clipboard reply was not typed: the program that asked no longer has the terminal")

            return
        }

        type(reply, reader.tab)
    }

    /// Whether the program that asked still has the terminal, as far as can be told.
    private func stillReads(_ reader: ClipboardReader) -> Bool {
        switch (reader.asker, foreground(reader.tab)) {
        case (_, nil):
            true

        case (_, .shell?):
            false

        case (.program(let asked)?, .program(let now)?):
            asked == now

        case (.shell?, .program?), (nil, .program?):
            true
        }
    }

    /// The clipboard's text now, `nil` when it has none.
    private var text: String? {
        pasteboard.string(forType: .string)
    }

    /// Whether a password manager marked what is on the clipboard as a password.
    private var isConcealed: Bool {
        pasteboard.types?.contains(NSPasteboard.PasteboardType("org.nspasteboard.ConcealedType")) ?? false
    }
}
