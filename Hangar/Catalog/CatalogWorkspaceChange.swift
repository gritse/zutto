//
//  CatalogWorkspaceChange.swift
//  Hangar
//

/// What the person changed of how a catalog's workspace is named or looks, which the
/// window asks of the agent (`WorkspacesState+CatalogEditing.swift`).
nonisolated enum CatalogWorkspaceChange: Equatable, Sendable {
    /// A name, without the blanks around it, or `nil` to be called after the first
    /// tab again.
    case rename(String?)

    /// An icon, by its symbol's name.
    case icon(String)

    /// A colour for the icon, by its name, or `nil` for the sidebar's own.
    case color(String?)

    /// The default icon in the sidebar's colour.
    case resetLook
}
