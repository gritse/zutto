//
//  NotSavedSection.swift
//  Zutto
//

import SwiftUI

/// Said over the machines when their list could not be written down, as on an iPhone that is
/// full. The engine writes it again at the next change.
struct NotSavedSection: View {
    var body: some View {
        Section {
            Label("Your machines could not be saved on this iPhone, which may be full. What you changed last is gone when Zutto ends.", systemImage: "exclamationmark.triangle")
        }
    }
}

#Preview {
    List {
        NotSavedSection()
    }
}
