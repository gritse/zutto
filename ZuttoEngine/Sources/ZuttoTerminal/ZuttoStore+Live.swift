//
//  ZuttoStore+Live.swift
//  ZuttoTerminal
//

#if os(iOS)

internal import UIKit
public import ZuttoEngine

extension ZuttoStore {
    /// The real one, made once: it keeps its files in the app's own folder and its key in the keychain, and connects
    /// to the person's machines once the app is in front. It has read the list when it is made, so the first screen
    /// shows the machines.
    public static let live = makeLive()

    /// The engine has no UIKit, so what only UIKit knows is handed to it here: what
    /// this phone is called, and when the app is in front.
    private static func makeLive() -> ZuttoStore {
        let store = ZuttoStore.live(deviceName: UIDevice.current.name)

        NotificationCenter.default.addObserver(forName: UIApplication.didBecomeActiveNotification, object: nil, queue: .main) { _ in
            MainActor.assumeIsolated {
                store.becameActive()
            }
        }

        // A store that is first asked for when the app is in front already was not
        // told so.
        if UIApplication.shared.applicationState == .active {
            store.becameActive()
        }

        return store
    }
}

#endif
