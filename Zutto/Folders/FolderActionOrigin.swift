//
//  FolderActionOrigin.swift
//  Zutto
//

/// Where the person chose a folder's Move Up or Move Down: in its menu, which gave the
/// keyboard to the sidebar, or as an action of VoiceOver's on the folder's name, which
/// leaves the keyboard where it is and VoiceOver on the folder.
nonisolated enum FolderActionOrigin: Equatable, Sendable {
    case menu
    case accessibility
}
