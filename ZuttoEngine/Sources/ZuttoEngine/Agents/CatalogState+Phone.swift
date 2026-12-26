//
//  CatalogState+Phone.swift
//  ZuttoEngine
//

internal import ZuttoClient

nonisolated extension CatalogState {
    /// The longest the phone waits before it tries again a machine whose agent was
    /// not reached. The shared library's waits grow from half a second, doubled each
    /// time, to what the app says (`CatalogRetry`): two minutes for the Mac's
    /// window, which runs on in the background, where nobody waits. The phone
    /// connects only while the app is in front, so somebody looks at the screen: a
    /// machine that is back is back within a quarter of a minute.
    ///
    /// Why not less. A try that does not reach the machine costs a few packets and
    /// no login; one that does is a login, at most one in a quarter of a minute
    /// then, and OpenSSH, which slows whoever logs in in vain
    /// (`PerSourcePenalties`), does not act on what comes to less than 15 s of
    /// penalty, where a login given up counts one. A machine that refused a login
    /// is held back a minute whatever this says (`ConnectionRecord.heldBackUntil`).
    /// And a machine that is connected is asked every five seconds whether it is
    /// there, so one that is not reached still costs less than one that is.
    static let phonesLongestWait = Duration.seconds(15)

    /// The catalogs the phone mirrors, with the phone's waits.
    init(ofThePhone zutto: String) {
        self.init(zutto: zutto, longestWait: Self.phonesLongestWait)
    }
}
