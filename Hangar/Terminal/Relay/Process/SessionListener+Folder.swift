//
//  SessionListener+Folder.swift
//  Hangar
//

import Darwin
import Foundation

// What a session asks of the folder its socket goes into, and of what is at the
// socket's path already, before it binds.

extension SessionListener {
    /// What only the person may do with the folder, and nobody else anything.
    private static let folderMode: mode_t = 0o700

    /// Makes the socket's folder when it is missing, for this user alone. A folder
    /// that is there has to be this user's, and nobody else's to use: it is refused
    /// otherwise, and never changed. Whoever points a session at a folder of their
    /// own does not find its mode changed by that.
    static func prepareFolder(of path: String) throws(SessionSocketError) {
        let folder = (path as NSString).deletingLastPathComponent

        if mkdir(folder, folderMode) == 0 {
            return
        }

        guard errno == EEXIST else {
            throw .failed(call: "mkdir", errno: errno)
        }

        // Not followed: a link to somewhere else is not a folder of ours.
        let status = try fileStatus(of: folder)

        guard status.st_mode & S_IFMT == S_IFDIR, status.st_uid == getuid() else {
            throw .folderNotOurs
        }

        guard status.st_mode & (S_IRWXG | S_IRWXO) == 0 else {
            throw .folderOpenToOthers
        }
    }

    /// Makes room at the path. What is there is connected to first. A session that
    /// listens is left alone. What nobody listens on, the socket a session that is
    /// gone left behind or a file that is no socket, is removed. Anything else that
    /// keeps a connection from being made is no reason to remove what is there.
    static func clear(_ path: String) throws(SessionSocketError) {
        var status = stat()

        guard lstat(path, &status) == 0 else {
            return
        }

        do throws(SessionSocketError) {
            Darwin.close(try SessionSocket.connect(to: path))
        } catch .noSession(let code) {
            if code != ENOENT {
                unlink(path)
            }

            return
        } catch {
            throw error
        }

        throw .inUse
    }

    /// What the file at a path is, without following a link.
    static func fileStatus(of path: String) throws(SessionSocketError) -> stat {
        var status = stat()

        guard lstat(path, &status) == 0 else {
            throw .failed(call: "lstat", errno: errno)
        }

        return status
    }
}
