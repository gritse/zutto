//
//  WorkspacesState+Outline.swift
//  ZuttoTests
//

@testable import Zutto

extension WorkspacesState {
    /// What This Mac's group of the sidebar lists, as text: names, and a folder's with
    /// what is in it in parentheses, `Work Infra(Play Build) Lab`.
    var sidebarOutline: String {
        Self.outline(sidebarSections.first?.items ?? [])
    }

    static func outline(_ items: [SidebarItem]) -> String {
        items.map { item in
            switch item {
            case .workspace(let workspace): workspace.name ?? "?"
            case .folder(let folder): folder.name + "(" + outline(folder.items) + ")"
            }
        }
        .joined(separator: " ")
    }
}
