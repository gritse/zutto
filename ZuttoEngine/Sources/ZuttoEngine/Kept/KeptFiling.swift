//
//  KeptFiling.swift
//  ZuttoEngine
//

internal import Foundation

/// Where the engine's files are kept: the folder on the phone, or one a test plays.
protocol KeptFiling {
    /// The bytes of a file, or `nil` when there is none.
    ///
    /// - Throws: When the file is there, or may be, and was not handed out.
    func read(_ file: KeptFile) throws -> Data?

    /// Writes a file whole, in place of the one there: afterwards it says either what
    /// it said before or this, never a part.
    func write(_ data: Data, to file: KeptFile) throws

    /// Moves a file out of the way, under a name nothing reads, and deletes nothing.
    /// A file that is not there is no error.
    func setAside(_ file: KeptFile) throws

    /// The bytes of a machine's list, or `nil` when none is kept.
    func readList(of machine: Machine.ID) throws -> Data?

    /// Writes a machine's list whole, in place of the one there.
    func writeList(_ data: Data, of machine: Machine.ID) throws

    /// Deletes a machine's list. One that is not there is no error.
    func removeList(of machine: Machine.ID) throws

    /// The bytes of how the terminals look, or `nil` when nobody changed it.
    func readLook() throws -> Data?

    /// Writes how the terminals look whole, in place of what is there.
    func writeLook(_ data: Data) throws

    /// The bytes of whether the person wants to be told of what happens on the machines
    /// (`PushFile`), or `nil` when nobody said so.
    func readPush() throws -> Data?

    /// Writes that whole, in place of what is there.
    func writePush(_ data: Data) throws
}
