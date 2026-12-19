//
//  AgentUpdateAlert.swift
//  Zutto
//

import SwiftUI

/// The alert that machines in the list need this version of Zutto, naming each with
/// what to do there, with the release's page to take it from.
struct AgentUpdateAlert: ViewModifier {
    /// The alert, while it is open.
    @Binding var notice: AgentUpdateNotice?

    /// This Zutto's version.
    let version: String

    /// Where this version's programs are.
    let releasePage: String

    @Environment(\.openURL) private var openURL

    func body(content: Content) -> some View {
        content
            .alert("Update Zutto on your other machines", isPresented: $notice.isPresent, presenting: notice) { _ in
                Button("Open Release Page") {
                    if let url = URL(string: releasePage) {
                        openURL(url)
                    }
                }

                Button("OK", role: .cancel) {}
            } message: { notice in
                Text(notice.message(version: version))
            }
    }
}

#Preview {
    Color.clear
        .frame(width: 420, height: 300)
        .modifier(AgentUpdateAlert(
            notice: .constant(AgentUpdateNotice(machines: [
                AgentUpdateNotice.Machine(name: "Studio Mac", kind: .mac),
                AgentUpdateNotice.Machine(name: "build-server", kind: .linux),
            ])),
            version: "0.1.4",
            releasePage: ReleasePage.releases
        ))
}
