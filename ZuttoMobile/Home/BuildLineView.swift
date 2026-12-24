//
//  BuildLineView.swift
//  Zutto
//

import SwiftUI

/// The lines at the end of Home that say what the app is. VoiceOver reads them as one
/// element.
struct BuildLineView: View {
    let line: BuildLine

    var body: some View {
        VStack(spacing: 2) {
            Text(line.app)
            Text(line.commit)
            Text(line.catalog)

            if let reach = line.reach {
                Text(reach)
            }
        }
        .font(.footnote)
        .foregroundStyle(.secondary)
        .multilineTextAlignment(.center)
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .combine)
    }
}

#Preview("The person's build") {
    BuildLineView(line: BuildLine(.sample()))
}

#Preview("A debug build with changes") {
    BuildLineView(line: BuildLine(.debugSample))
}
