//
//  ImagePasteAction.swift
//  Zutto
//

nonisolated enum ImagePasteAction: Equatable, Sendable {
    /// A paste in a tab on another machine found images to send there
    /// (`ImagePasteTrigger`), on a key or by a drop. Nothing was pasted or typed yet.
    case pasted(WorkspaceTab.ID, ImagePasteTrigger, from: ImagePasteOrigin)

    /// The machine kept the tab's images, at these paths.
    case staged(WorkspaceTab.ID, paths: [String])

    /// The machine did not keep the tab's images: nothing of them is left there, and
    /// nothing is pasted.
    case failed(WorkspaceTab.ID, ImageStagingError)

    /// The paths of the images kept on the machine of this name could not be pasted:
    /// the tab has no terminal any more.
    case notPasted(WorkspaceTab.ID, machine: String)

    /// The tab's note of this number was shown long enough.
    case noteEnded(WorkspaceTab.ID, number: Int)

    var tab: WorkspaceTab.ID {
        switch self {
        case .pasted(let tab, _, _), .staged(let tab, _), .failed(let tab, _), .notPasted(let tab, _), .noteEnded(let tab, _): tab
        }
    }
}
