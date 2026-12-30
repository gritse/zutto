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
    ///
    /// It sees by itself when the app is left and when it comes back, so no screen passes a scene's phase on: it
    /// lets go of every connection when the app goes to the background, and makes them again when the app is in
    /// front again.
    public static let live = makeLive()

    /// The engine has no UIKit, so what only UIKit knows is handed to it here: what
    /// this phone is called, when the app is in front and when it was left, the time
    /// the system gives it after that, and Apple's token for it.
    ///
    /// The app is left when it goes to the background, not when it only becomes
    /// inactive, as under Control Centre, the app switcher or a question of the
    /// system's.
    private static func makeLive() -> ZuttoStore {
        let store = ZuttoStore.live(deviceName: UIDevice.current.name, background: AppBackgroundTime(), pushTokens: AppPushTokens())

        NotificationCenter.default.addObserver(forName: UIApplication.didBecomeActiveNotification, object: nil, queue: .main) { _ in
            MainActor.assumeIsolated {
                store.becameActive()
            }
        }

        NotificationCenter.default.addObserver(forName: UIApplication.willResignActiveNotification, object: nil, queue: .main) { _ in
            MainActor.assumeIsolated {
                store.resignedActive()
            }
        }

        NotificationCenter.default.addObserver(forName: UIApplication.didEnterBackgroundNotification, object: nil, queue: .main) { _ in
            MainActor.assumeIsolated {
                store.enteredBackground()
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
