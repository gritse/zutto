//
//  ListKeeper.swift
//  ZuttoEngine
//

internal import Foundation
internal import os

/// Reads, writes and deletes the machines' lists, at once, as the files are small. A
/// list is only a help until the machine tells its own: one that cannot be read is as
/// good as none and is written over, and nothing that fails here is told to a person.
final class ListKeeper {
    /// Receives the lists that were read.
    var onAction: (MobileAction) -> Void = { _ in }

    private let files: any KeptFiling

    init(files: any KeptFiling) {
        self.files = files
    }

    func execute(_ effect: ListsEffect) {
        switch effect {
        case .read(let machines):
            let lists = machines.reduce(into: [:]) { $0[$1] = read($1) }

            if !lists.isEmpty {
                onAction(.savedListsRead(lists))
            }

        case .write(let machine, let list):
            attempt("written") {
                try files.writeList(try KeptFormat.bytes(of: SavedListFile(list)), of: machine)
            }

        case .remove(let machine):
            attempt("deleted") {
                try files.removeList(of: machine)
            }
        }
    }

    private func read(_ machine: Machine.ID) -> SavedList? {
        var data: Data?

        attempt("handed out") {
            data = try files.readList(of: machine)
        }

        guard let data else {
            return nil
        }

        guard case .found(let file) = KeptFormat.reading(data, as: SavedListFile.self) else {
            EngineLog.kept.error("A machine's list cannot be read, and is asked of the machine")

            return nil
        }

        return file.list
    }

    /// An error is logged by where it is from and its number, as its words name files.
    private func attempt(_ what: String, _ work: () throws -> Void) {
        do {
            try work()
        } catch {
            let error = error as NSError

            EngineLog.kept.error("A machine's list was not \(what, privacy: .public): \(error.domain, privacy: .public) \(error.code, privacy: .public)")
        }
    }
}
