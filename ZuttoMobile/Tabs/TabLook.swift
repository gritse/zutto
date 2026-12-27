//
//  TabLook.swift
//  Zutto
//

import SwiftUI
import ZuttoEngine

/// What a tab that is not open looks like: the last picture of its terminal, or the icon of
/// its program when it was not opened on this phone yet.
struct TabLook: View {
    let tab: WorkspaceTab
    let picture: Image?

    var body: some View {
        Color.clear
            .overlay {
                if let picture {
                    TerminalPicture(picture: picture)
                } else {
                    // The program's icon, not the workspace's, which all its tabs have.
                    ListRowIconView(icon: ListRowIcon(of: tab, in: nil))
                        .font(.system(size: 48))
                }
            }
    }
}

#Preview {
    TabLook(tab: ZuttoStore.preview().tabsWithNews[0], picture: nil)
}
