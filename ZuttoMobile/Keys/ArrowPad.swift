//
//  ArrowPad.swift
//  Zutto
//

import SwiftUI
import ZuttoEngine

/// The four arrow keys in the room of one: a finger goes from it to the side of an arrow
/// (`ArrowDrag`). It feels at once that the pad has it, and then, lighter, each press.
struct ArrowPad: View {
    let terminal: TabTerminal

    @State private var drag = ArrowDrag()

    /// Whether a finger is on it: the system says so also of one that it takes away.
    @GestureState private var isTouched = false

    /// Counts the presses, for the finger to feel.
    @State private var presses = 0

    @Environment(\.isEnabled) private var isEnabled

    var body: some View {
        Image(systemName: "dpad")
            .font(.system(size: 21, weight: .medium))
            .foregroundStyle(isTouched ? AnyShapeStyle(.tint) : AnyShapeStyle(.primary))
            .frame(width: RowKeyStyle.size, height: RowKeyStyle.size)
            .opacity(isEnabled ? 1 : 0.3)
            .contentShape(.rect)
            .gesture(
                DragGesture(minimumDistance: 0)
                    .updating($isTouched) { _, isTouched, _ in
                        isTouched = true
                    }
                    .onChanged { finger in
                        if let arrow = drag.move(to: finger.translation) {
                            press(arrow)
                        }
                    }
            )
            .task(id: isTouched) {
                await holdOrLetGo()
            }
            .task(id: drag.isRepeating ? drag.arrow : nil) {
                await pressOnAndOn()
            }
            .sensoryFeedback(trigger: isTouched) { _, isTouched in
                isTouched ? .impact(weight: .medium) : nil
            }
            .sensoryFeedback(.impact(weight: .light), trigger: presses)
            .accessibilityElement()
            .accessibilityLabel(Text("Arrow Keys"))
            .accessibilityActions {
                Button("Up") { press(.up) }
                Button("Down") { press(.down) }
                Button("Left") { press(.left) }
                Button("Right") { press(.right) }
            }
    }

    private func press(_ arrow: TerminalInput) {
        if terminal.press(arrow) {
            presses += 1
        }
    }

    private func holdOrLetGo() async {
        drag = ArrowDrag()

        if isTouched, (try? await Task.sleep(for: ArrowDrag.hold)) != nil, let arrow = drag.finishHold() {
            press(arrow)
        }
    }

    private func pressOnAndOn() async {
        guard drag.isRepeating, let arrow = drag.arrow else {
            return
        }

        var count = 0

        while (try? await Task.sleep(for: ArrowDrag.pause(before: count))) != nil {
            press(arrow)
            count += 1
        }
    }
}

#Preview {
    ArrowPad(terminal: .preview())
}
