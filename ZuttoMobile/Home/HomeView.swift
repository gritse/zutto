//
//  HomeView.swift
//  Zutto
//

import SwiftUI

/// The app's first screen: the machines with their workspaces and tabs, once there are
/// any, and at its end what the app is. Until then it says that there is no machine.
///
/// It is plain text in the system's text styles: how the app looks is not decided yet,
/// and nothing here settles it.
///
/// What it shows scrolls, so that the largest text sizes and a low window lose nothing,
/// and fills the screen's height when it is shorter, so that the note stands in the
/// middle and the build's lines at the end.
struct HomeView: View {
    /// What the app is, said at the end.
    let build: BuildLine

    var body: some View {
        GeometryReader { geometry in
            ScrollView {
                VStack(spacing: 0) {
                    NoMachinesView()
                        .frame(maxHeight: .infinity)

                    BuildLineView(line: build)
                }
                .padding()
                .frame(maxWidth: .infinity, minHeight: geometry.size.height)
            }
            .scrollBounceBehavior(.basedOnSize)
        }
    }
}

#Preview("The person's build") {
    HomeView(build: BuildLine(.sample()))
}

#Preview("A debug build") {
    HomeView(build: BuildLine(.debugSample))
}
