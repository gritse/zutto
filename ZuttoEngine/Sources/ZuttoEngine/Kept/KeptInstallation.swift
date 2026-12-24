//
//  KeptInstallation.swift
//  ZuttoEngine
//

/// The installation's id as the keychain keeps it: what sessions tell this app from
/// another Zutto by. It is made once per phone and never moves to another.
///
///     {"format":1,"id":"7C9E6679-7425-40DE-944B-E07FC1F90AE7"}
nonisolated struct KeptInstallation: Codable, Equatable, Sendable {
    var format = KeptFormat.current
    var id: String
}
