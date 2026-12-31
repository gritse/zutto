//
//  CatalogPlace.swift
//  Zutto
//

import Foundation

/// Where Zutto Agent keeps the catalog of a build of Zutto, beside the build's
/// copies of the agent: the file, and the lock that whoever writes it holds.
///
/// ```
/// ~/Library/Application Support/Zutto/Catalog/catalog.json
/// ~/Library/Application Support/Zutto/Catalog/lock
/// ~/Library/Application Support/Zutto/Catalog/settings.json
/// ~/Library/Application Support/Zutto/Catalog/programs.json
/// ~/Library/Application Support/Zutto/Catalog/push.json
/// ```
///
/// A debug build has its own in `Zutto.debug/`, as it has its own sessions.
public nonisolated struct CatalogPlace: Equatable, Sendable {
    /// The folder the file is in.
    public let folder: String

    /// The lock whoever writes the file holds.
    public let lock: String

    /// - Parameters:
    ///   - folder: The folder the file is in.
    ///   - lock: The lock, or `nil` for one beside the file: a system that keeps it
    ///     elsewhere says where.
    public init(folder: String, lock: String? = nil) {
        self.folder = folder
        self.lock = lock ?? folder + "/lock"
    }

    /// The catalog.
    public var file: String {
        folder + "/catalog.json"
    }

    /// The settings of the Zutto on the Mac, as the agent keeps them
    /// (`CatalogSettings`): beside the catalog, and not in it, so that an agent that
    /// does not know them leaves them as they are.
    public var settings: String {
        folder + "/settings.json"
    }

    /// The colors in effect, as the Zutto on the Mac told them last
    /// (`CatalogSettings.colors`): one object, as a `restyle` carries them, beside
    /// the catalog, so that a holder started before any Zutto connects has them.
    public var colors: String {
        folder + "/colors.json"
    }

    /// The listed programs the sessions run, each with what it was started with, by
    /// the session's id (`ListedProgram`): one object, beside the catalog and not in
    /// it, so that no subscriber is told a program's arguments and an agent that does
    /// not know the file leaves it alone.
    public var programs: String {
        folder + "/programs.json"
    }

    /// The phones that are told when a program needs the person, with what each was told
    /// (`PushFile`): one object, beside the catalog and not in it, so that no subscriber is
    /// told how a phone is reached and an agent that does not know the file leaves it alone.
    public var push: String {
        folder + "/push.json"
    }

    /// Why each of these phones was told something, or was not (`PushLog`): lines for a person to
    /// read, the newest last. No program reads them.
    public var pushLog: String {
        folder + "/push.log"
    }

    /// The folder the holders of the catalog's sessions write the scripts of the shell
    /// integration under, each program's in a folder of its own named by what they
    /// say (`ShellIntegration.write(under:)`), which a shell reads as it starts.
    ///
    /// `nil` for a catalog whose folder is no absolute path, as that of a Linux agent
    /// whose `HOME` is a relative one: a holder takes the folder only as an absolute
    /// path, and refuses its whole command line otherwise (`HolderShell`), so the
    /// session would not start. Such a catalog's shells are started as they are.
    public var shellIntegration: String? {
        folder.hasPrefix("/") ? folder + "/shell-integration" : nil
    }
}
