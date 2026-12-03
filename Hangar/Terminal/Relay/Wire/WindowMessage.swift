//
//  WindowMessage.swift
//  Hangar
//

/// A message from a window to a session as it is written in JSON, on the control
/// channel: its type by name, and what that type carries, if anything.
///
/// ```json
/// {"type":"resize","size":{"cell_height":36,"cell_width":16,"cols":120,"rows":40}}
/// ```
///
/// A type this build does not know is read all the same, and then skipped: that is how
/// a newer window says something new to an older session.
nonisolated struct WindowMessage: Codable, Equatable, Sendable {
    /// The types of message a window sends, by their names in a message, written
    /// out so that renaming a case cannot change what travels.
    enum Kind: String, Sendable {
        case hello = "hello"
        case start = "start"
        case resize = "resize"
        case restyle = "restyle"
        case attach = "attach"
        case detach = "detach"
        case clearProgramStatus = "clear_program_status"
        case terminate = "terminate"
    }

    var type: String

    var hello: WireHello?
    var start: ShellStart?
    var size: TerminalSize?
    var colors: WindowColors?

    private enum CodingKeys: String, CodingKey {
        case type, hello, start, size, colors
    }

    init(_ kind: Kind, hello: WireHello? = nil, start: ShellStart? = nil, size: TerminalSize? = nil, colors: WindowColors? = nil) {
        type = kind.rawValue

        self.hello = hello
        self.start = start
        self.size = size
        self.colors = colors
    }

    /// The message as its frame.
    var frame: WireFrame {
        WireFrame(.control, payload: WireJSON.encode(self))
    }
}
