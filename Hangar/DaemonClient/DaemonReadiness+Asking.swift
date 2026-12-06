//
//  DaemonReadiness+Asking.swift
//  Hangar
//

import Darwin

// Asking the daemon who it is, and reading its answer against this app: which build
// it runs, and from where.

extension DaemonReadiness {
    /// Asks the daemon which build it is.
    ///
    /// - Parameter waiting: Whether a daemon of this build is waited for, for as
    ///   long as one has to answer: asked again and again until one does or the
    ///   time is up.
    func answer(waiting: Bool) async -> DaemonRoute.Answer {
        let deadline = ContinuousClock.now + (waiting ? times.settle : .zero)

        while true {
            let answer = await askOnce()

            guard answer != .thisBuild, ContinuousClock.now < deadline else {
                return answer
            }

            try? await Task.sleep(for: times.pause)
        }
    }

    private func askOnce() async -> DaemonRoute.Answer {
        let hello: DaemonHello

        do throws(DaemonAskError) {
            hello = try await daemon.hello()
        } catch {
            return .none
        }

        // A daemon whose program is elsewhere starts sessions from there, or none
        // when nothing is there any more: whatever build it says it is.
        guard let executable, let theirs = hello.executable, isSameProgram(executable, theirs) else {
            return .otherCopy
        }

        guard let build, hello.build == build.text else {
            return .otherBuild
        }

        return .thisBuild
    }

    /// Whether two paths lead to the same file, as the system tells files apart: by
    /// the device it is on and its number there. Paths are not compared as text,
    /// which differs in the case of a letter or by a link on the way for one and
    /// the same file. A path that leads to nothing, as the old one of an app that
    /// was moved, leads to no file that is the same as any.
    static func isSameFile(_ one: String, _ other: String) -> Bool {
        var first = stat()
        var second = stat()

        guard stat(one, &first) == 0, stat(other, &second) == 0 else {
            return false
        }

        return first.st_dev == second.st_dev && first.st_ino == second.st_ino
    }
}
