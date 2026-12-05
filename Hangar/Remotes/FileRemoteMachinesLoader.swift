//
//  FileRemoteMachinesLoader.swift
//  Hangar
//

import Foundation

/// Reads the machines from `remotes.json` in Hangar's config folder.
///
/// The file may be a symbolic link, as it is when a dotfiles manager puts it in place:
/// the link is followed. Nothing is ever written to the file.
struct FileRemoteMachinesLoader: RemoteMachinesLoading {
    /// The folder holding `remotes.json`. The app takes it from `StorageLocations`.
    let directory: URL

    func load() throws(RemoteMachinesError) -> RemoteMachineList {
        let file = ConfigFolder(url: directory).remotes
        let data: Data

        do {
            data = try Data(contentsOf: file)
        } catch CocoaError.fileReadNoSuchFile {
            // A link that leads nowhere reads as a missing file, and is not one: the
            // person has a list, and it cannot be reached right now.
            guard !Self.isLink(file) else {
                throw .inaccessible(reason: "It is a link to a file that is not there.")
            }

            // Nobody has to list a machine: without the file there are none.
            return RemoteMachineList()
        } catch {
            throw .inaccessible(reason: Self.reason(of: error))
        }

        return try RemoteMachineList(json: data)
    }

    private static func isLink(_ file: URL) -> Bool {
        (try? FileManager.default.destinationOfSymbolicLink(atPath: file.path)) != nil
    }

    /// Why the file could not be opened: what Foundation says, and the system's own
    /// reason underneath, which says what Foundation's words leave out, such as that a
    /// folder is where the file should be.
    private static func reason(of error: any Error) -> String {
        let error = error as NSError

        guard let underlying = error.userInfo[NSUnderlyingErrorKey] as? NSError,
              let detail = underlying.localizedFailureReason else {
            return error.localizedDescription
        }

        return "\(error.localizedDescription) \(detail)."
    }
}
