//
//  NewMachineOffer.swift
//  Zutto
//

import SwiftUI
import ZuttoEngine

/// Offers the form of a new machine that was filled in when the app ended: as the app starts, or
/// once the phone hands out what it says, and not over the notice of a list that cannot be read.
///
/// It is apart from the screen, which would be drawn anew with each letter of the form.
struct NewMachineOffer: ViewModifier {
    @Environment(ZuttoStore.self) private var store

    let offer: () -> Void

    func body(content: Content) -> some View {
        content.onChange(of: isDue, initial: true) {
            if isDue {
                offer()
            }
        }
    }

    private var isDue: Bool {
        store.newMachineForm != nil && StorageNotice(store.storage) == nil
    }
}
