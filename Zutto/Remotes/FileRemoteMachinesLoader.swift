//
//  FileRemoteMachinesLoader.swift
//  Zutto
//

import Foundation

/// Reads the machines from `remotes.json` in Zutto's config folder, and changes them there.
///
/// The file may be a symbolic link, as it is when a dotfiles manager puts it in place:
/// the link is followed. The file is written only when the person changes a machine in
/// the window (`RemoteMachinesText`), with the care the config is (`ConfigFile.change`).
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
                throw .inaccessible(reason: String(localized: "It is a link to a file that is not there."))
            }

            // So does a config folder that is such a link, as a dotfiles manager
            // leaves one whose folder is on a volume that is not there now.
            guard !Self.isLinkToNowhere(directory) else {
                throw Self.folderIsLinkToNowhere
            }

            // Nobody has to list a machine: without the file there are none.
            return RemoteMachineList()
        } catch {
            throw .inaccessible(reason: Self.reason(of: error))
        }

        return try RemoteMachineList(json: data)
    }

    func edit(_ edit: RemotesEdit) throws(RemoteMachinesError) {
        guard !Self.isLinkToNowhere(directory) else {
            throw Self.folderIsLinkToNowhere
        }

        var refusal: RemoteMachinesError?

        do {
            try ConfigFile.change(ConfigFolder(url: directory).remotes) { data in
                do throws(RemoteMachinesError) {
                    return try RemoteMachinesText.edited(data, by: edit)
                } catch {
                    refusal = error

                    return nil
                }
            }
        } catch {
            throw RemoteMachinesError(error)
        }

        if let refusal {
            throw refusal
        }
    }

    private static let folderIsLinkToNowhere = RemoteMachinesError.inaccessible(
        reason: String(localized: "Zutto's config folder is a link to a folder that is not there.")
    )

    private static func isLink(_ file: URL) -> Bool {
        (try? FileManager.default.destinationOfSymbolicLink(atPath: file.path)) != nil
    }

    /// Whether a folder is a link, and nothing is where it leads. Asking whether a
    /// file exists follows links.
    private static func isLinkToNowhere(_ folder: URL) -> Bool {
        let path = folder.path(percentEncoded: false)
        let withoutSlash = path.count > 1 && path.hasSuffix("/") ? String(path.dropLast()) : path

        guard (try? FileManager.default.destinationOfSymbolicLink(atPath: withoutSlash)) != nil else {
            return false
        }

        return !FileManager.default.fileExists(atPath: withoutSlash)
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
