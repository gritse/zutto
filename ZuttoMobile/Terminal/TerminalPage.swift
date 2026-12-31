//
//  TerminalPage.swift
//  Zutto
//

import SwiftUI
import ZuttoEngine
import ZuttoTerminal

/// A terminal with what is said over it. Until it is there, the picture it had when it was
/// seen last is in its place. That it is being opened is said only once it takes a while:
/// it is there within a moment as a rule. While it has the keyboard, the row of keys is
/// between the two, or in its place the field for a message, which stays without the
/// keyboard too.
struct TerminalPage: View {
    let terminal: TabTerminal
    let style: TerminalStyle
    let pictures: TerminalPictures
    let drafts: MessageDrafts

    /// Whether the page goes into a card, where there is no room to say anything.
    let isLeaving: Bool

    /// Whether another tab is on its way into its place: nothing is typed here any more.
    var isLeft = false

    /// Whether the page is not to be seen, or on its way there: nobody looks at the tab.
    var isHidden = false

    /// Told the size a pinch gave the text; `nil`: it cannot be pinched now.
    var onTextSize: ((Int) -> Void)?

    /// Where the tab's name is in the bar.
    var namePlace: NamePlace?

    /// The tab that is being opened for a while already. By its id, as another tab takes its place in the
    /// same page: a mere "yes" was still there for that one's first moment.
    @State private var slowTab: WorkspaceTab.ID?

    @Environment(\.dynamicTypeSize) private var typeSize

    /// How high the field for a message is, which grows over the terminal.
    @State private var fieldHeight: CGFloat = 0

    @State private var screenSize = CGSize.zero

    /// How high the parts of the notice were when it was there last.
    @State private var noticeHeights: [NoticeLayout.Part: CGFloat] = [:]
    @State private var noticeTitleSize = CGSize.zero

    /// What the field and the row of keys leave free at the bottom, on an iPad.
    @State private var corner = WindowCorner.Room()

    var body: some View {
        let hasBar = drafts[terminal.id].isOpen || terminal.isFocused

        VStack(spacing: 0) {
            screen

            if drafts[terminal.id].isOpen {
                // A message of several lines grows over the terminal, which would be drawn
                // anew in another size with each line otherwise.
                Color.clear
                    .frame(height: KeyRow.height)
                    .overlay(alignment: .bottom) {
                        MessageBar(terminal: terminal, drafts: drafts, isLeaving: isLeaving, isLeft: isLeft, notice: isNoticeInStrip ? notice : nil)
                            .id(terminal.id)
                            // As high as it wants to be, and not as the room it is laid over.
                            .fixedSize(horizontal: false, vertical: true)
                            .onGeometryChange(for: CGFloat.self, of: \.size.height) { fieldHeight = $0 }
                            .padding(.trailing, corner.beside)
                    }
            } else if terminal.isFocused {
                KeyRow(terminal: terminal) { drafts.open(terminal.id) }
                    .padding(.trailing, corner.beside)
            }
        }
        .padding(.bottom, hasBar ? corner.below : 0)
        // With the size, as the inset can stay the same when the iPad is turned.
        .onGeometryChange(for: [CGFloat].self) { [$0.safeAreaInsets.bottom, $0.size.width, $0.size.height] } action: { place in
            let room = WindowCorner.room(above: place[0], isTurned: WindowCorner.isTurned)

            // With the keyboard that comes or goes. On an iPhone it is never another.
            if room != corner {
                withAnimation(.smooth(duration: 0.25)) {
                    corner = room
                }
            }
        }
        .onChange(of: typeSize) {
            // What is not there is not measured: it comes back for that.
            noticeHeights = [:]
        }
        .onChange(of: KeyboardPlace(of: terminal)) { old, new in
            drafts.keyboardMoved(from: old, to: new)
        }
        .modifier(RefusalFeedback(terminal: terminal))
        .task(id: drafts[terminal.id].message?.files) {
            await drafts.loadPreviews(in: terminal.id)
        }
        .task(id: terminal.id) {
            await pictures.load(terminal.id)
        }
        .task(id: terminal.id) {
            slowTab = nil

            if (try? await Task.sleep(for: .milliseconds(700))) != nil {
                slowTab = terminal.id
            }
        }
    }

    private var screen: some View {
        let notice = notice
        let isInStrip = isNoticeInStrip

        return TerminalSurface(terminal, style: style, isHidden: isHidden, pictures: pictures, onTextSize: onTextSize)
            .overlay {
                if !terminal.hasPicture, let picture = pictures[terminal.id] {
                    TerminalPicture(picture: picture)
                }
            }
            .opacity(notice == nil ? 1 : 0.3)
            .onGeometryChange(for: CGSize.self, of: \.size) { screenSize = $0 }
            .overlay {
                // Out of the way it is not there at all: faded out, its button was still there for VoiceOver.
                if let notice, !isInStrip {
                    NoticePlace(covered: covered) {
                        TerminalNoticeView(notice: notice, terminal: terminal) { noticeHeights[$0] = $1 }
                    }
                }
            }
            .overlay(alignment: .top) {
                if let notice, isInStrip {
                    NoticeTitle(notice: notice)
                        .onGeometryChange(for: CGSize.self, of: \.size) { noticeTitleSize = $0 }
                        .modifier(UnderName(place: namePlace, title: noticeTitleSize.width, width: screenSize.width))
                        .padding(.top, NoticePlace.titleTop(for: noticeTitleSize.height, in: screenSize.height, covered: covered))
                        .opacity(NoticePlace.hasRoom(for: noticeTitleSize.height, in: screenSize.height, covered: covered) ? 1 : 0)
                        .allowsHitTesting(false)
                }
            }
            .overlay(alignment: .top) {
                if terminal.saysKeysAreInDoubt, !isLeaving {
                    KeysInDoubtNote { terminal.doubtfulInput = nil }
                }
            }
    }

    /// How much of the terminal the field for a message lies over.
    private var covered: CGFloat {
        drafts[terminal.id].isOpen ? max(fieldHeight - KeyRow.height, 0) : 0
    }

    /// Whether only the notice's title is seen, under the bar. Its button is in the field for a message then; where that is
    /// not open, a notice with a button stays as it is.
    private var isNoticeInStrip: Bool {
        guard let notice, drafts[terminal.id].isOpen || notice.action == nil else {
            return false
        }

        // What stays last of it.
        let part = noticeHeights[notice.action == nil ? .title : .button] ?? 0

        return NoticePlace.isFull(for: part, in: screenSize.height, covered: covered)
    }

    private var notice: TerminalNotice? {
        if isLeaving || (terminal.cover == .opening(isSlow: false) && slowTab != terminal.id) {
            return nil
        }

        return TerminalNotice(terminal.cover)
    }
}

#Preview {
    let store = ZuttoStore.preview()

    TerminalPage(
        terminal: store.terminal(for: store.tabsWithNews[0].id),
        style: .standard,
        pictures: TerminalPictures(),
        drafts: MessageDrafts(store.messages),
        isLeaving: false
    )
    .environment(store)
}
