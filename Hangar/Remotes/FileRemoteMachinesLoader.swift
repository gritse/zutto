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
        let data: Data

        do {
            data = try Data(contentsOf: ConfigFolder(url: directory).remotes)
        } catch CocoaError.fileReadNoSuchFile {
            // Nobody has to list a machine: without the file there are none.
            return RemoteMachineList()
        } catch {
            throw .inaccessible(reason: error.localizedDescription)
        }

        return try RemoteMachineList(json: data)
    }
}
