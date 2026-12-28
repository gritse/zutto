//
//  SurfaceController+Pinching.swift
//  ZuttoTerminal
//

#if os(iOS)

internal import SwiftTerm
internal import UIKit
internal import ZuttoEngine

// A pinch changes the size of the text. Every size gives the terminal another grid, and a program
// draws itself anew for each it is told: so while the fingers move, what is there is only drawn larger or
// smaller, a tick for each whole point, and the terminal takes its new font, and its session hears of
// one size, when they are lifted.

extension SurfaceController: UIGestureRecognizerDelegate {
    /// How long the last picture of a pinch stays. The library draws a new font in one of its next frames, and until
    /// then what it drew before.
    static let endOfPinchStays = Duration.milliseconds(120)

    func addPinch() {
        let recognizer = UIPinchGestureRecognizer(target: self, action: #selector(pinched))

        recognizer.delegate = self
        view.addGestureRecognizer(recognizer)
    }

    /// Only over a terminal that nothing covers, and where somebody keeps the size.
    func gestureRecognizerShouldBegin(_ recognizer: UIGestureRecognizer) -> Bool {
        canPinch
    }

    var canPinch: Bool {
        onTextSize != nil && isInSightAndUncovered && terminal.hasPicture && terminal.cover == nil && !holdsSizes
    }

    /// The terminal scrolls with two fingers too, and must not keep a pinch from beginning.
    func gestureRecognizer(_ recognizer: UIGestureRecognizer, shouldRecognizeSimultaneouslyWith other: UIGestureRecognizer) -> Bool {
        other is UIPanGestureRecognizer && other.view is PhoneTerminalView
    }

    @objc private func pinched(_ recognizer: UIPinchGestureRecognizer) {
        switch recognizer.state {
        case .began:
            beginPinch()

        case .changed:
            movePinch(to: recognizer.scale)

        case .ended:
            endPinch(taking: true)

        case .cancelled, .failed:
            endPinch(taking: false)

        default:
            break
        }
    }

    func beginPinch() {
        guard canPinch else {
            return
        }

        removeEndOfPinch()

        // What one types at stays in sight: the end of the terminal, where its cursor is in the lower half.
        if let state = hosted.last?.terminalStateSnapshot() {
            pinchesFromTheEnd = state.cursor.row * 2 > state.dimensions.rows
        }

        pinch = TextPinch(from: Int(style.fontSize.rounded()), within: ZuttoStore.terminalTextSizes)

        ticks.prepare()
    }

    func movePinch(to scale: Double) {
        guard var moved = pinch else {
            return
        }

        let isAnotherSize = moved.move(to: scale)

        if moved.isMeant, pinch?.isMeant == false {
            endWhatTheFirstFingerBegan()
        }

        pinch = moved

        guard isAnotherSize else {
            return
        }

        ticks.selectionChanged()
        drawPinch()
    }

    /// The terminal's scroll, the marking of text, and for a program that reads the mouse or has the whole screen the
    /// wheel steps or arrow keys it is sent. Until the pinch is meant, two fingers may as well be scrolling.
    private func endWhatTheFirstFingerBegan() {
        for terminal in hosted {
            for case let pan as UIPanGestureRecognizer in terminal.gestureRecognizers ?? [] where pan.isEnabled {
                pan.isEnabled = false
                pan.isEnabled = true
            }
        }
    }

    /// - Parameter takes: Whether the terminal takes the size: not when the system took the pinch away.
    func endPinch(taking takes: Bool) {
        guard let pinch else {
            return
        }

        let takes = takes && pinch.size != pinch.base

        if takes {
            keepEndOfPinch()
        }

        self.pinch = nil
        drawPinch()

        if takes {
            var next = style

            next.fontSize = CGFloat(pinch.size)

            // Here at once, so that the old size is not seen again until the app hands it down.
            show(terminal, style: next)
            onTextSize?(pinch.size)
        }

        layoutMoved()
    }

    /// Lays the terminal as the pinch has it on the screen over the terminal, for a moment: the text would be seen in
    /// its old size otherwise, between the enlarged one and the new.
    private func keepEndOfPinch() {
        guard let end = view.snapshotView(afterScreenUpdates: false) else {
            return
        }

        end.isUserInteractionEnabled = false
        end.isAccessibilityElement = false
        view.addSubview(end)
        endOfPinch = end

        Task { [weak self, weak end] in
            try? await Task.sleep(for: Self.endOfPinchStays)

            // A pinch that began since took it away, and may have left another.
            if let end, end === self?.endOfPinch {
                self?.removeEndOfPinch()
            }
        }
    }

    private func removeEndOfPinch() {
        endOfPinch?.removeFromSuperview()
        endOfPinch = nil
    }

    /// Draws the terminal in the size the pinch is at, from the left, and from its top or its end.
    private func drawPinch() {
        CATransaction.begin()
        CATransaction.setDisableActions(true)

        defer {
            CATransaction.commit()
        }

        guard let pinch, let shown = hosted.last else {
            view.layer.sublayerTransform = CATransform3DIdentity

            return
        }

        let scale = pinch.drawnScale
        let bounds = view.bounds

        // The transform is about the layer's middle.
        let x = -bounds.width / 2
        let y = (pinchesFromTheEnd ? shown.frame.maxY : 0) - bounds.height / 2

        var transform = CATransform3DMakeTranslation(x, y, 0)

        transform = CATransform3DScale(transform, scale, scale, 1)
        view.layer.sublayerTransform = CATransform3DTranslate(transform, -x, -y, 0)
    }
}

#endif
