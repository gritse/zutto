//
//  TerminalSurface.swift
//  ZuttoTerminal
//

#if os(iOS)

public import SwiftUI
public import ZuttoEngine

/// The terminal itself. In sight its tab is attached, out of sight it is let go; its frame decides the grid, in
/// whole rows from its top, with the style's background below them. It has no key row and no notice of its own: a
/// screen lays its own over and beside it, on what `TabTerminal` says.
///
/// | What happens | What follows |
/// |---|---|
/// | The surface is pushed | Its tab attaches |
/// | A swipe back that is not finished | Nothing is let go, nothing attaches below |
/// | Popped | Let go |
/// | A sheet or a full-screen cover over it | Stays attached; the keyboard comes back to it afterwards, unless a text field took it meanwhile |
/// | Its own screen is a sheet or a cover | As any screen: attached, and it takes the keyboard |
/// | A screen pushed on top | Let go; attaches again when it is back in sight |
/// | Rotation, the keyboard coming and going | One change of size when the movement ends; until then the terminal keeps its size, its last rows in sight |
/// | A frame of less than one row or two columns | No size is told: the session keeps the one it has |
/// | The same surface is handed another `TabTerminal` | Lets the old one go, attaches the new |
/// | A pinch, where `onTextSize` is given and nothing covers the terminal | The text is larger or smaller, and one change of size when the fingers are lifted |
/// | Two surfaces for one tab | The one that came into sight last has the terminal; nothing is attached twice |
/// | `isHidden`: the screen has something of its own over it, or draws it not at all | Stays attached; the person is not taken to look at it, so what finishes stays news and a phone may be told |
/// | The app is left | The session is told that this screen lets go; the last picture stays, covered |
///
/// A screen that wants its tab let go under a full-screen cover takes the surface out of its view while the cover
/// is up.
public struct TerminalSurface: UIViewControllerRepresentable {
    private let terminal: TabTerminal
    private let style: TerminalStyle
    private let isHidden: Bool
    private let pictures: TerminalPictures?
    private let onTextSize: ((Int) -> Void)?

    /// - Parameters:
    ///   - isHidden: Whether the screen itself hides the terminal and keeps it in its place, as under an overlay or
    ///     with no opacity. A sheet is said by `ZuttoStore.isUnderASheet(_:)`.
    ///   - pictures: Where the terminal's last picture is kept as the surface goes out of sight; `nil`: nowhere.
    ///   - onTextSize: Told the size the person gave the text with a pinch, within `ZuttoStore.terminalTextSizes`,
    ///     to be handed back with the style; `nil`: a pinch does nothing. While the fingers move the terminal is
    ///     only drawn in another size, and its program is told of one when they are lifted.
    public init(_ terminal: TabTerminal, style: TerminalStyle = .standard, isHidden: Bool = false, pictures: TerminalPictures? = nil, onTextSize: ((Int) -> Void)? = nil) {
        self.terminal = terminal
        self.style = style
        self.isHidden = isHidden
        self.pictures = pictures
        self.onTextSize = onTextSize
    }

    public func makeUIViewController(context: Context) -> UIViewController {
        let controller = SurfaceController(terminal: terminal, style: style)

        controller.isHidden = isHidden
        controller.onTextSize = onTextSize

        controller.openLink = { [openURL = context.environment.openURL] url in
            openURL(url)
        }

        controller.pictures = pictures

        return controller
    }

    public func updateUIViewController(_ controller: UIViewController, context: Context) {
        guard let controller = controller as? SurfaceController else {
            return
        }

        controller.openLink = { [openURL = context.environment.openURL] url in
            openURL(url)
        }

        controller.pictures = pictures
        controller.onTextSize = onTextSize
        controller.isHidden = isHidden
        controller.show(terminal, style: style)
    }

    public static func dismantleUIViewController(_ controller: UIViewController, coordinator: Void) {
        (controller as? SurfaceController)?.wasTakenAway()
    }
}

#endif
