//
//  ImagePasteAction.swift
//  Hangar
//

nonisolated enum ImagePasteAction: Equatable, Sendable {
    /// A paste in a tab on another machine found images to send there
    /// (`ImagePasteTrigger`).
    case pasted(WorkspaceTab.ID, [PastedImage])

    /// The machine kept the tab's images, at these paths.
    case staged(WorkspaceTab.ID, paths: [String])

    /// The machine did not keep the tab's images: nothing is pasted.
    case failed(WorkspaceTab.ID, ImageStagingError)

    /// The tab's note of this number was shown long enough.
    case noteEnded(WorkspaceTab.ID, number: Int)

    var tab: WorkspaceTab.ID {
        switch self {
        case .pasted(let tab, _), .staged(let tab, _), .failed(let tab, _), .noteEnded(let tab, _): tab
        }
    }
}
