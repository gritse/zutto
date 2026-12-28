//
//  LookKeeper.swift
//  ZuttoEngine
//

internal import Foundation
internal import Observation
internal import os

/// Keeps how the terminals look between two runs. Nothing depends on it, so what cannot be read or
/// written is told to nobody, and the terminals look as they do before anybody changed that. What a newer app
/// wrote is not written over: a change is then for this run alone.
@Observable
final class LookKeeper {
    private(set) var textSize = LookFile.standardTextSize

    /// Whether the file was handed out, or there is none.
    @ObservationIgnored private var isRead = false

    /// Whether the person changed something before the file was handed out, which is what counts then.
    @ObservationIgnored private var isOwed = false
    @ObservationIgnored private var isFromANewerApp = false
    @ObservationIgnored private let files: any KeptFiling

    init(files: any KeptFiling) {
        self.files = files
        read()
    }

    /// Reads the file, unless that was done: the phone may not hand it out before it was unlocked. What the person
    /// changed since stays, and is written now that it is known that no newer app wrote the file.
    func read() {
        guard !isRead else {
            return
        }

        do {
            let data = try files.readLook()

            isRead = true

            switch data.map({ KeptFormat.reading($0, as: LookFile.self) }) {
            case .found(let file) where !isOwed: textSize = Self.kept(file.textSize)
            case .unreadable(let isFromANewerApp): self.isFromANewerApp = isFromANewerApp
            default: break
            }
        } catch {
            log("handed out", error)
        }

        if isRead, isOwed {
            write()
        }
    }

    func set(textSize size: Int) {
        let size = Self.kept(size)

        guard size != textSize else {
            return
        }

        textSize = size

        if isRead {
            write()
        } else {
            isOwed = true
        }
    }

    private func write() {
        isOwed = false

        guard !isFromANewerApp else {
            return
        }

        do {
            try files.writeLook(KeptFormat.bytes(of: LookFile(textSize: textSize)))
        } catch {
            log("written", error)
        }
    }

    private static func kept(_ size: Int) -> Int {
        min(max(size, LookFile.textSizes.lowerBound), LookFile.textSizes.upperBound)
    }

    private func log(_ what: String, _ error: any Error) {
        let error = error as NSError

        EngineLog.kept.error("How the terminals look was not \(what, privacy: .public): \(error.domain, privacy: .public) \(error.code, privacy: .public)")
    }
}
