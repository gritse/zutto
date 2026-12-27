//
//  ZuttoStore+Finding.swift
//  ZuttoMobileTests
//

import Testing
import ZuttoEngine
@testable import ZuttoMobile

@MainActor extension ZuttoStore {
    /// The first machine's workspace of this name.
    func workspace(called name: String) throws -> Workspace {
        try #require(machines.first?.workspaces?.first { $0.label == name })
    }

    /// The first machine's folder of this name, at any depth.
    func folder(called name: String) throws -> WorkspaceFolder {
        try #require(machines.first?.items?.allFolders.first { $0.name == name })
    }

    /// The names at the top level of the first machine, in order.
    var topLevel: [String] {
        (machines.first?.items ?? []).names
    }
}

@MainActor extension [ListItem] {
    var names: [String] {
        map { item in
            switch item {
            case .workspace(let workspace): workspace.label
            case .folder(let folder): folder.name
            }
        }
    }
}
