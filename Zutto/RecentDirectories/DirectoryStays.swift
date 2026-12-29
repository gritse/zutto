//
//  DirectoryStays.swift
//  Zutto
//

/// How long the person was in directories that are not listed yet, over all their
/// visits in this run. Only the directories visited last are remembered.
nonisolated struct DirectoryStays {
    /// How many directories are remembered.
    static let rememberedAtMost = 100

    /// The time in each directory, the one visited last at the end.
    private var stays: [(directory: RecentDirectory, time: Duration)] = []

    /// The time spent in a directory so far.
    func time(in directory: RecentDirectory) -> Duration {
        stays.first { $0.directory == directory }?.time ?? .zero
    }

    /// Adds the time of another visit.
    mutating func add(_ time: Duration, in directory: RecentDirectory) {
        let total = self.time(in: directory) + time

        forget(directory)
        stays.append((directory, total))

        if stays.count > Self.rememberedAtMost {
            stays.removeFirst()
        }
    }

    /// Starts a directory again from nothing.
    mutating func forget(_ directory: RecentDirectory) {
        stays.removeAll { $0.directory == directory }
    }
}
