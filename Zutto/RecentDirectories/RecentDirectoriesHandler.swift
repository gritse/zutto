//
//  RecentDirectoriesHandler.swift
//  Zutto
//

import os

/// Carries out what the recent directories ask for: their file, and the clock that says
/// when the person was in a directory for long enough. It waits only while time in a
/// directory counts, once, for as long as is left, and wakes for nothing else.
final class RecentDirectoriesHandler {
    /// Receives an answer, as the action that tells the window.
    var onAction: (RecentDirectoriesAction) -> Void = { _ in }

    /// How long the person is in a directory, over all their visits in this run, before
    /// it is listed: longer than one is on the way to another.
    static let usualStay = Duration.seconds(10)

    /// How much later than asked a wait may end before the Mac is taken to have slept.
    private static let lateAtMost = Duration.seconds(2)

    /// The directory whose time is being counted, since when, how much was missing then,
    /// and the wait for it.
    private struct Count {
        var directory: RecentDirectory
        var start: ContinuousClock.Instant
        var left: Duration
        var wait: Task<Void, Never>
    }

    private let store: any RecentDirectoriesStoring
    private let timing: any RetryTiming
    private let stay: Duration
    private let logger = Logger(subsystem: "com.secfolder.Zutto", category: "RecentDirectories")

    private var stays = DirectoryStays()
    private var count: Count?

    /// - Parameters:
    ///   - store: Where the directories are kept between launches.
    ///   - timing: What the wait goes by.
    ///   - stay: How long the person is in a directory before it is listed.
    init(store: any RecentDirectoriesStoring, timing: any RetryTiming, stay: Duration = usualStay) {
        self.store = store
        self.timing = timing
        self.stay = stay
    }

    func execute(_ effect: RecentDirectoriesEffect) {
        switch effect {
        case .load:
            load()

        case .save(let directories):
            save(directories)

        case .count(let directory):
            stopCounting()
            startCounting(directory)

        case .stopCounting:
            stopCounting()

        case .forgetStay(let directory):
            stays.forget(directory)

        case .forgetStays:
            stays = DirectoryStays()

        case .resolve(let path):
            resolve(path)

        case .lookFor(let directory):
            look(for: directory)
        }
    }

    private func load() {
        do {
            onAction(.loaded(try store.load(), home: store.home))
        } catch {
            logger.error("\(error.message, privacy: .public)")

            if case .unreadable = error {
                onAction(.loaded([], home: store.home))
            } else {
                onAction(.leftAlone(home: store.home))
            }
        }
    }

    private func save(_ directories: [RecentDirectory]) {
        do {
            try store.save(directories)
        } catch {
            logger.error("\(error.message, privacy: .public)")
        }
    }

    private func resolve(_ path: String) {
        Task { [weak self, store] in
            let resolved = await store.resolved(path)

            self?.onAction(.chosen(RecentDirectory(path: resolved)))
        }
    }

    private func look(for directory: RecentDirectory) {
        Task { [weak self, store] in
            if await !store.isThere(directory.path) {
                self?.onAction(.notThere(directory))
            }
        }
    }

    private func startCounting(_ directory: RecentDirectory) {
        let left = max(stay - stays.time(in: directory), .zero)

        let wait = Task { [weak self, timing] in
            guard (try? await timing.sleep(for: left)) != nil, !Task.isCancelled else {
                return
            }

            self?.finishCounting()
        }

        count = Count(directory: directory, start: timing.now, left: left, wait: wait)
    }

    private func stopCounting() {
        guard let count else {
            return
        }

        count.wait.cancel()
        self.count = nil

        let time = timing.now - count.start

        // The time while the Mac slept is in it, and is no time the person was there.
        if time <= count.left + Self.lateAtMost {
            stays.add(time, in: count.directory)
        }
    }

    private func finishCounting() {
        guard let count else {
            return
        }

        self.count = nil

        // The Mac slept meanwhile: the person is there from now on.
        guard timing.now - count.start <= count.left + Self.lateAtMost else {
            startCounting(count.directory)

            return
        }

        stays.forget(count.directory)
        onAction(.stayed(count.directory))
    }
}
