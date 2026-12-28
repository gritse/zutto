//
//  TabCard.swift
//  Zutto
//

import SwiftUI
import ZuttoEngine
import ZuttoTerminal

/// A tab as a card: the last picture of its terminal, or the icon of its program when it
/// was not opened on this phone yet, and under it its name and what its program does. It is
/// closed with its ✕ or by a swipe to the left.
struct TabCard: View {
    static let cornerRadius: CGFloat = 16

    /// Between the picture and the card's edge, so that its round corners cut no text.
    static let margin: CGFloat = 8

    @Environment(ZuttoStore.self) private var store
    @Environment(CardFrames.self) private var frames

    let tab: WorkspaceTab
    let picture: Image?
    let background: Color

    /// The width of the terminal's page by its height.
    let shape: CGFloat

    let open: () -> Void
    let cameIntoSight: () -> Void

    @State private var closing: ClosingQuestion?

    /// How far a swipe has moved the card, and how wide it is.
    @State private var swiped: CGFloat = 0
    @State private var width: CGFloat = 0

    var body: some View {
        Button { open() } label: {
            VStack(spacing: 8) {
                // What it shows is said under it.
                page
                    .accessibilityHidden(true)

                HStack(spacing: 4) {
                    // The program's icon, not the workspace's, which is the same on every card.
                    ListRowIconView(icon: ListRowIcon(of: tab, in: nil))

                    Text(verbatim: tab.label)
                        .lineLimit(1)

                    if let signal = tab.signal {
                        SignalSymbol(signal: signal)
                    }
                }
                .font(.footnote.weight(.medium))
            }
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
        .accessibilitySortPriority(1)
        .overlay(alignment: .topTrailing) {
            if tab.takesChanges {
                closeButton
            }
        }
        // The card is said before the button that lies on it.
        .accessibilityElement(children: .contain)
        .onGeometryChange(for: CGFloat.self, of: \.size.width) { width = $0 }
        .offset(x: swiped)
        .opacity(width > 0 ? 1 + swiped / (width * 1.5) : 1)
        .gesture(HorizontalSwipe(
            isEnabled: tab.takesChanges,
            // To the right the card stays. It is a swipe all the same, and no tap.
            moved: { swiped = min(0, $0) },
            ended: { swipeEnded(distance: $0, speed: $1) }
        ))
        .confirmationDialog("Close “\(tab.label)”?", item: $closing, titleVisibility: .visible) { question in
            Button("Close", role: .destructive) { close(question) }
        } message: { _ in
            Text("This ends everything that runs there.")
        }
    }

    private var page: some View {
        TabLook(tab: tab, picture: picture)
            .aspectRatio(shape, contentMode: .fit)
            .onGeometryChange(for: CGRect.self) { $0.frame(in: .named(CardFrames.space)) } action: { frame in
                frames.frames[tab.id] = frame
                cameIntoSight()
            }
            .padding(Self.margin)
            .background(background)
            .clipShape(.rect(cornerRadius: Self.cornerRadius))
            .overlay {
                RoundedRectangle(cornerRadius: Self.cornerRadius)
                    .strokeBorder(.separator)
            }
    }

    private var closeButton: some View {
        Button {
            withAnimation {
                closing = store.closeUnlessAsking(store.closingQuestion(for: tab.id))
            }
        } label: {
            Image(systemName: "xmark")
                .font(.footnote.weight(.semibold))
                // Its circle does not grow with the text.
                .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
                .frame(width: 30, height: 30)
                .glassEffect(.regular.interactive(), in: .circle)
                // As large as a finger needs it.
                .frame(width: 44, height: 44)
                .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text("Close \(tab.label)"))
    }

    /// The card goes on to the left and its tab closes, or it comes back: the swipe was too
    /// short, or somebody has to be asked first.
    private func swipeEnded(distance: CGFloat, speed: CGFloat) {
        let closes = CardSwipe.closes(distance: distance, speed: speed, width: width)
        let question = closes ? store.closingQuestion(for: tab.id) : nil

        guard let question, !question.needsAsking else {
            closing = question

            withAnimation(.snappy) {
                swiped = 0
            }

            return
        }

        withAnimation(.easeOut(duration: 0.2)) {
            swiped = -width * 1.5
        } completion: {
            close(question)

            // The tab went, or its machine refused and it is still there, or there again. The card that
            // was moved out of the way comes back with it, and not before the list has let go of one that
            // went.
            Task {
                try? await Task.sleep(for: .milliseconds(500))

                withAnimation(.snappy) {
                    swiped = 0
                }
            }
        }
    }

    private func close(_ question: ClosingQuestion) {
        withAnimation {
            store.close(question)
        }
    }
}

#Preview {
    let store = ZuttoStore.preview()

    TabCard(tab: store.tabsWithNews[0], picture: nil, background: TerminalStyle.standard.dark.background, shape: 0.55) {} cameIntoSight: {}
        .frame(width: 180)
        .environment(store)
        .environment(CardFrames())
}
