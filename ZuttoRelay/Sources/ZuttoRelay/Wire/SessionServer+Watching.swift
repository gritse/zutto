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
// What the program reported is told to watchers with when each state of a record
// began (`RelayProgramStatus.entered`). The session takes the times, where its
// terminal reads each report (`RelayScreenHost`), and they are kept here with the
// records: a watcher that connects later, as the agent that takes the catalog over
// does, is told the times the one before was told, and they are gone only with the
// session. They say facts and nothing is decided by them here. The window's own stream
// is told the records without them (`SessionServer+Forwarding.swift`), and a paint
// says none.
//
// The title is told to watchers once it has held for a moment, and not again while
// it is the one they have (`settleTheTitle`): a shell with Zutto's script sets a title
// as each command starts and takes it down at the prompt, and whoever shows a tab
// without being its window would otherwise show the name of every short command for
// a second. A title that waits is told at once when the program reports its status,
// as a program's title and its status belong together. The window itself gets every
// title in its own stream, and holds them a moment itself.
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

        // It was told the title as it is at this moment, which may be one that has
        // not held yet: what that settles to is told it as any other watcher, each
        // only what it does not have.
        if let title {
            titlesTold[number] = title
        }
    }

    /// Takes note of what a watcher is told, and tells every watcher, before the
    /// window has it: the end of the shell then reaches a watcher before the session
    /// ends for it. What a program reported is told with its times, each time the
    /// session tells it, also when no state changed and so no time.
    func tellWatchers(of output: RelayOutput) {
        switch output {
        case .titleChanged(let title):
            self.title = title
            settleTheTitle()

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

        // A title that came with what a program reports of itself is the program's,
        // not the name of a command that may be over in a moment: it is told with
        // the status, as the two were always told together.
        if case .programStatusChanged = output {
            tellAHeldTitleNow()
        }
    }

    /// Has the title that was just set told to the watchers once it has held for a
    /// while (`titleSettle`), and to none that was told it last: the name of a
    /// command that is over within that while is followed by the title of the prompt,
    /// which they have, and is told to nobody. A title that keeps changing is told as
    /// it is a longer while after its first change that was not told
    /// (`titleInterval`). So a program's title that turns goes on moving for whoever
    /// only watches when its turn takes that while or longer; one that comes back
    /// sooner to the frame the watchers have counts from there anew each time, and
    /// they stay on that frame while it turns, which is as good as any other.
    ///
    /// What the window gets is not held: its own titles come in its own stream.
    private func settleTheTitle() {
        titleSettling?.cancel()
        titleSettling = nil
        titleSettlings += 1

        // Back at what every watcher has, or nobody watches: nothing is left to tell.
        guard let title, watchers.keys.contains(where: { titlesTold[$0] != title }) else {
            titleUntoldSince = nil

            return
        }

        let now = ContinuousClock.now
        let since = titleUntoldSince ?? now
        let wait = min(titleSettle, since + titleInterval - now)

        titleUntoldSince = since

        titleSettling = Task { [weak self, number = titleSettlings] in
            try? await Task.sleep(for: wait)
            await self?.titleSettled(number)
        }
    }

    /// Tells a title that waits to have held, at once.
    private func tellAHeldTitleNow() {
        guard titleSettling != nil else {
            return
        }

        titleSettling?.cancel()
        titleSettled(titleSettlings)
    }

    /// The wait of that number ended: when it is still the one, the title is told
    /// to every watcher that does not have it.
    private func titleSettled(_ number: Int) {
        guard number == titleSettlings else {
            return
        }

        titleSettling = nil
        titleUntoldSince = nil

        guard let title else {
            return
        }

        let bytes = WireFrame.encoded(SessionEvent.output(.titleChanged(title)).frames)

        for (watcher, transport) in watchers where titlesTold[watcher] != title {
            transport.send(bytes)
            titlesTold[watcher] = title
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

        titlesTold[number] = nil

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
