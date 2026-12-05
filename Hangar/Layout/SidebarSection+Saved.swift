//
//  SidebarSection+Saved.swift
//  Hangar
//

// Both directions between the groups of the sidebar that are collapsed, as the state
// has them, and as they are kept between launches.

nonisolated extension Set<SidebarSection.ID> {
    /// Whether this Mac's group is among them, as it is kept: left out when it is not.
    var savedThisMac: Bool? {
        contains(.thisMac) ? true : nil
    }

    /// The machines whose groups are among them, as they are kept: by name and in
    /// alphabetical order, so that the same groups are always written the same way,
    /// and left out without one.
    var savedMachines: [String]? {
        let names = compactMap(\.machine).sorted()

        return names.isEmpty ? nil : names
    }

    /// The groups a layout was saved with as collapsed.
    init(saved layout: SavedLayout) {
        self.init((layout.collapsedMachines ?? []).map(SidebarSection.ID.machine))

        if layout.isThisMacCollapsed == true {
            insert(.thisMac)
        }
    }
}
