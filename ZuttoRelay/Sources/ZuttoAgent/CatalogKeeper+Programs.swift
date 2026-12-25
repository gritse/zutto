//
//  CatalogKeeper+Programs.swift
//  Zutto Agent
//

import Foundation
import ZuttoRelay

// The programs that come back with their tabs: the ones the person listed
// (`CatalogSettings.restorePrograms`), each kept for the session it runs in with the
// arguments it was started with (`ListedProgram`), so that a new shell of the session
// can be typed the line that starts it again.
//
// They are kept in a file of their own beside the catalog (`CatalogPlace.programs`),
// one object of the sessions' ids, each with its program's arguments, and not in the
// catalog: no subscriber is told them, and an agent that does not know the file
// leaves it alone. It is written at once whenever it changes, so that nothing waits
// to be written when the agent ends, and as the catalog is (`CatalogFile.replace`):
// the person's alone from the start, and always whole.
//
// A program is kept when a look finds it in front of its session
// (`CatalogKeeper+Facts.swift`), and what it was started with is read once for a
// process and the program it runs, not at every look. It is forgotten once its
// session's shell has been back at its prompt, or has had another program in front,
// for a while (`SessionReports.programPause`) and a fresh look still finds it so:
// longer than a line may take to be typed into a new shell, so that a session that
// was just started again keeps its program until that runs. Only what can be told
// counts: a session that is not `running`, a holder that is being ended and a shell
// that cannot be read say nothing, and nothing is forgotten for them. A process in
// front that says nothing of itself is not the program: another user's (`sudo`), or
// one that still has its shell's arguments, a moment before it runs its own. It is
// asked again at every look, and the wait is given up when the program is there.
//
// A session that is started again, in any of the three ways, has the line that
// starts its program again typed into its new shell (`programLine(for:)`, through
// `CatalogKeeper+Tracking.swift`), unless Claude Code's line is typed there. The list
// is asked again then, so a program taken off it meanwhile does not come back.

extension CatalogKeeper {
    /// The programs in their file, or none: a file that is missing, or that cannot
    /// be read, which the log says.
    static func readPrograms(at path: String, log: SessionLog) -> [String: [String]] {
        guard let data = FileManager.default.contents(atPath: path) else {
            return [:]
        }

        guard let programs = try? JSONDecoder().decode([String: [String]].self, from: data) else {
            log.error("The programs in \(path) cannot be read: none comes back with its tab")

            return [:]
        }

        return programs
    }

    /// Takes the programs their file had at the agent's start: those of the sessions
    /// the catalog has. With one of another session among them, as of one that was
    /// closed while no agent ran, the file is written anew, so that no arguments of a
    /// session that is gone stay on the disk.
    func take(programsRead read: [String: [String]]) {
        reports.programs = read.filter { catalog.session($0.key) != nil }

        if reports.programs.count != read.count {
            writePrograms()
        }
    }

    /// Takes what a look found in front of a session: a listed program is kept, and
    /// one that is no longer in front begins to be forgotten.
    func noteProgram(in session: CatalogSession, facts: CatalogFacts) {
        switch keepProgramInFront(of: session, facts: facts) {
        case true?:
            reports.programLeaving.removeValue(forKey: session.id)?.cancel()

        case false?:
            forgetProgramLater(of: session.id)

        case nil:
            break
        }
    }

    /// The same for a session nobody looks at, as nobody subscribes, when its holder
    /// says that its shell is at its prompt: only one that has a program kept is
    /// looked at then, as that is all the look is for.
    func noteProgramUnwatched(in session: CatalogSession) {
        guard reports.programs[session.id] != nil, let facts = holding.holder(at: session.socket).flatMap(reports.lookAtHolder) else {
            return
        }

        noteProgram(in: session, facts: facts)
    }

    /// The sessions whose end these events tell keep their programs: a wait that
    /// began before the end forgets nothing, and what a new shell of theirs runs is
    /// read anew.
    func keepPrograms(ofWhatEndedIn events: [CatalogEvent]) {
        for event in events where event.event == CatalogEvent.sessionEndedWord {
            guard let id = event.session?.id else {
                continue
            }

            reports.programLeaving.removeValue(forKey: id)?.cancel()
            reports.programsSeen[id] = nil
        }
    }

    /// Drops the program of a session the catalog closed, without writing the file:
    /// whoever calls writes it once, for all the sessions that closed together
    /// (`letGo`).
    func dropProgram(of id: String) {
        reports.programLeaving.removeValue(forKey: id)?.cancel()
        reports.programsSeen[id] = nil
        reports.programs[id] = nil
    }

    /// The line that starts the listed program a session ran again, typed into its
    /// new shell, or `nil`: for a session that has none kept, for a program that is
    /// not listed any more, and in a directory that is not there, as the new shell
    /// then starts at home, where the program was not started.
    ///
    /// A script is typed by itself when it can be run by itself from where the new
    /// shell starts (`ListedProgram.line`): asked now and not when it was kept, as
    /// the file may be gone by now.
    func programLine(for session: CatalogSession) -> String? {
        guard let arguments = reports.programs[session.id], let directory = session.directory, Self.isFolder(directory) else {
            return nil
        }

        return ListedProgram.line(for: arguments, among: settings.restoredPrograms) { script in
            Self.canRun(script.hasPrefix("/") ? script : directory + "/" + script)
        }
    }

    /// Whether a path is a script that can be run by itself: a regular file with the
    /// right to be run and a `#!` line, which chooses its interpreter. One without
    /// that line is a file the person handed an interpreter themselves, as in
    /// `python3 ./tui.py`, where a Mac says python with its whole path too, and a
    /// shell would hand it to `sh`.
    ///
    /// What it is, is asked before it is opened: opening a named pipe would wait for
    /// whoever writes to it, on the main actor.
    private static func canRun(_ path: String) -> Bool {
        var status = stat()

        guard stat(path, &status) == 0, status.st_mode & S_IFMT == S_IFREG,
              FileManager.default.isExecutableFile(atPath: path), let file = FileHandle(forReadingAtPath: path) else {
            return false
        }

        defer {
            try? file.close()
        }

        return (try? file.read(upToCount: 2)) == Data("#!".utf8)
    }

    /// Keeps the listed program in front of a session with its arguments, and says
    /// whether one is in front, or `nil` when that cannot be told: the session does
    /// not run, or the look could not read what is in front.
    ///
    /// A process that does not say what it was started with is not the program, and
    /// is asked again at the next look: another user's (`sudo`), whose arguments the
    /// system keeps to itself, and a child of the login shell seen before it runs its
    /// program, which still has the shell's (`-zsh`).
    private func keepProgramInFront(of session: CatalogSession, facts: CatalogFacts) -> Bool? {
        guard session.state == .running, let atPrompt = facts.atPrompt, let pid = facts.pid else {
            return nil
        }

        // Most people list no program, and most sessions run none: nothing is read.
        guard !settings.restoredPrograms.isEmpty || reports.programs[session.id] != nil else {
            return false
        }

        // A process seen before the prompt is over, and its number may be another's.
        guard !atPrompt else {
            reports.programsSeen[session.id] = nil

            return false
        }

        // The same process running the same program was started with the same.
        if let seen = reports.programsSeen[session.id], seen.pid == pid, seen.executable == facts.executable {
            return seen.isKept
        }

        guard let arguments = reports.argumentsOf(pid), arguments.first?.unicodeScalars.first != "-" else {
            return false
        }

        let kept = ListedProgram.kept(arguments, among: settings.restoredPrograms)

        reports.programsSeen[session.id] = SessionReports.ProgramSeen(pid: pid, executable: facts.executable, isKept: kept != nil)

        guard let kept else {
            // Said once for a process, and without its arguments, as everywhere.
            if let name = ListedProgram.name(in: arguments, among: settings.restoredPrograms) {
                log.notice("The session \(session.id) runs \(name) with arguments that are not kept: it does not come back with its tab")
            }

            return false
        }

        if reports.programs[session.id] != kept {
            reports.programs[session.id] = kept
            log.notice("The session \(session.id) runs \(ListedProgram.name(in: kept, among: settings.restoredPrograms) ?? ""), which comes back with its tab")
            writePrograms()
        }

        return true
    }

    /// Starts the wait after which a session's program is forgotten, when it has one
    /// and no wait is on its way.
    private func forgetProgramLater(of id: String) {
        guard reports.programs[id] != nil, reports.programLeaving[id] == nil else {
            return
        }

        reports.programLeaving[id] = Task { [weak self, pause = reports.programPause] in
            try? await Task.sleep(for: pause)

            guard !Task.isCancelled else {
                return
            }

            self?.programLeft(id)
        }
    }

    /// The wait is over: the session is looked at afresh, as nobody may have looked
    /// meanwhile, and its program is forgotten only when it is still not in front.
    private func programLeft(_ id: String) {
        reports.programLeaving[id] = nil

        guard !isClosed, let session = catalog.session(id), let facts = holding.holder(at: session.socket).flatMap(reports.lookAtHolder) else {
            return
        }

        guard keepProgramInFront(of: session, facts: facts) == false, reports.programs.removeValue(forKey: id) != nil else {
            return
        }

        log.notice("The program of the session \(id) is no longer in front: it does not come back with its tab")
        writePrograms()
    }

    /// Writes the programs of the sessions the catalog has into their file, whole,
    /// as the catalog is written (`CatalogFile.replace`), and so for the person alone
    /// to read at every moment: the arguments may say more than the log, which names
    /// no argument, should. A file that could not be written is said in the log, and
    /// the programs stay kept in memory, for the next change to write.
    func writePrograms() {
        guard !isClosed else {
            return
        }

        let path = file.place.programs
        let kept = reports.programs.filter { catalog.session($0.key) != nil }
        let encoder = JSONEncoder()

        encoder.outputFormatting = .sortedKeys

        let error: Int32? = if let data = try? encoder.encode(kept) {
            file.replace(path, with: Array(data))
        } else {
            EINVAL
        }

        if let error {
            log.error("The programs that come back with their tabs were not kept: \(path) could not be written (\(String(cString: strerror(error))))")
        }
    }
}
