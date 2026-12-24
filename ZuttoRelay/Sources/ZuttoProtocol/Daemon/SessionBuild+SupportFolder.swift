//
//  SessionBuild+SupportFolder.swift
//  Zutto
//

public nonisolated extension SessionBuild {
    /// The folder in Application Support that has this build's copies of Zutto
    /// Agent in `Agents/`, and the link to the one that keeps the catalog in `bin/`,
    /// which a Zutto on another Mac names to reach that agent. The tests' build
    /// names one that no build uses: no test copies an agent there.
    var supportFolder: String {
        switch self {
        case .release: "Zutto"
        case .debug: "Zutto.debug"
        case .tests: "Zutto.tests"
        }
    }
}
