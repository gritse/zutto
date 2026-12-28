//
//  AttachmentChoice.swift
//  Zutto
//

/// What is chosen for a message while its sheet is up: the photos that are ticked in the strip,
/// and what comes from the camera, all photos or the files beside them.
struct AttachmentChoice {
    /// How many the message still takes.
    let room: Int

    /// The photos that are ticked, in the order they were.
    var ticked: [AttachmentSource] = []

    /// How many there is room for beside the ticked ones.
    var roomBeside: Int {
        max(room - ticked.count, 0)
    }

    /// Everything that was chosen, the ticked photos first. More than there is room for stays in
    /// it, for the message to say so.
    func adding(_ others: [AttachmentSource]) -> [AttachmentSource] {
        ticked + others
    }
}
