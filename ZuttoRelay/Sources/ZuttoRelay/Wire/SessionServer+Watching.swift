//
//  SessionServer+Watching.swift
//  Zutto
//

// Watchers: connections that said in their `hello` that they watch (`WireFeature.watch`).
// A watcher is no window. It replaces nobody, counts for nothing in how long the
// session lives, and gets no output, only what the program in the session reported
// of itself, the title, whose window is there, and the shell's end: first as they
// are when it says `hello`, then each change, in order with what the window gets. Zutto Agent watches the holders of its catalog so, whether a window is
// there or not.
//
// A watcher alone is told that the shell said it may be in another folder
// (`RelayOutput.directoryReported`), a word with no value: the agent then looks where
// the shell is, at once and not at its next look. It is told before the title that
// came in the same output, and no window is told it.
//
// Of what a watcher sends, only `close` and `restyle` are read: its colors are in
// `SessionServer+WatcherColors.swift`.

extension SessionServer {
    /// How many ended watchers are kept to be drained: a session that lives long is
    /// watched by many in turn, and only the last ones can still be writing.
    static let endedWatchersKept = 4

    /// Takes a connection that said it watches, and tells it what it watches as it is.
    func watch(on transport: any WireTransport, number: Int) {
        log.notice("A watcher connected: it is told the program's status, the window, the title and the shell's end")

        watchers[number] = transport

        for event in watchedNow {
            transport.send(WireFrame.encoded(event.frames))
        }
    }

    /// Takes note of what a watcher is told, and tells every watcher, before the
    /// window has it: the end of the shell then reaches a watcher before the session
    /// ends for it.
    func tellWatchers(of output: RelayOutput) {
        switch output {
        case .titleChanged(let title):
            self.title = title
            tellWatchersTheTitle()

            return

        case .programStatusChanged(let records):
            programStatus = records

        case .directoryReported:
            tellWatchersOfTheDirectory()

            return

        case .shellExited, .shellFailedToStart:
            break

        default:
            return
        }

        let bytes = WireFrame.encoded(SessionEvent.output(output).frames)

        for watcher in watchers.values {
            watcher.send(bytes)
        }
    }

    /// Tells the watchers the title now, unless one was told within the interval:
    /// then the title as it is at the interval's end.
    private func tellWatchersTheTitle() {
        guard titleWait == nil else {
            titleWaits = true

            return
        }

        if let title {
            let bytes = WireFrame.encoded(SessionEvent.output(.titleChanged(title)).frames)

            for watcher in watchers.values {
                watcher.send(bytes)
            }
        }

        titleWait = Task { [weak self, titleInterval] in
            try? await Task.sleep(for: titleInterval)
            await self?.titleWaitEnded()
        }
    }

    private func titleWaitEnded() {
        titleWait = nil

        if titleWaits {
            titleWaits = false
            tellWatchersTheTitle()
        }
    }

    /// Tells the watchers that the shell may be in another folder now, unless they
    /// were told within the interval: then once more at the interval's end, for
    /// everything said meanwhile. The first is told at once, as the folder is to be
    /// there before a title that is taken down uncovers it.
    private func tellWatchersOfTheDirectory() {
        guard directoryWait == nil else {
            directoryWaits = true

            return
        }

        let bytes = WireFrame.encoded(SessionEvent.output(.directoryReported).frames)

        for watcher in watchers.values {
            watcher.send(bytes)
        }

        directoryWait = Task { [weak self, directoryInterval] in
            try? await Task.sleep(for: directoryInterval)
            await self?.directoryWaitEnded()
        }
    }

    private func directoryWaitEnded() {
        directoryWait = nil

        if directoryWaits {
            directoryWaits = false
            tellWatchersOfTheDirectory()
        }
    }

    /// Tells every watcher which Zutto's window is there now: when one came, also in
    /// another's place, and when the one there went with none in its place. A Zutto
    /// whose window another one replaced learns so, through the agent, when nobody
    /// shows the session any more, and one whose connection was lost, whether another
    /// Zutto took the session meanwhile.
    func tellWatchersOfTheWindow() {
        let bytes = WireFrame.encoded(SessionEvent.window(connection?.zutto ?? "").frames)

        for watcher in watchers.values {
            watcher.send(bytes)
        }
    }

    /// Ends a watcher, telling it why when the session ends it.
    func endWatcher(_ number: Int, telling close: WireClose?) {
        guard let watcher = watchers.removeValue(forKey: number) else {
            return
        }

        end(watcher, telling: close)
    }

    /// Ends every watcher, as the session ends.
    func endWatchers(telling close: WireClose?) {
        for number in watchers.keys {
            endWatcher(number, telling: close)
        }
    }

    /// Ends a connection that is not the window: a watcher, or one that never said
    /// `hello` or was refused at it.
    func end(_ transport: any WireTransport, telling close: WireClose?) {
        if let close {
            transport.send(WireFrame.encoded(SessionEvent.closed(close).frames))
        }

        transport.close()
        endedWatchers.append(transport)

        if endedWatchers.count > Self.endedWatchersKept {
            endedWatchers.removeFirst()
        }
    }

    /// What a watcher is told when it connects: the program's status, even none,
    /// whose window is there, the title, if there is one, and the shell's end, if it
    /// came.
    private var watchedNow: [SessionEvent] {
        var events: [SessionEvent] = [.output(.programStatusChanged(programStatus)), .window(connection?.zutto ?? "")]

        if let title {
            events.append(.output(.titleChanged(title)))
        }

        if let shellEnd {
            events.append(.output(shellEnd))
        }

        return events
    }
}
