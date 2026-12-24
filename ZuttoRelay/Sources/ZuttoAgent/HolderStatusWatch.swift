//
//  HolderStatusWatch.swift
//  Zutto Agent
//

import ZuttoRelay

/// Hears what a holder tells a watcher (`WireFeature.watch`): what the program in its
/// session reported of itself (OSC 7501, any program that speaks it), the title, and
/// the end of its shell, first as they are and then each change, until the holder
/// ends; and each time its shell said that it may be in another folder. A watcher is
/// no window: the holder's window, if one is there, goes on.
///
/// Only a holder whose command line says it takes watchers is dialled
/// (`HolderProcess.isWatchable`): an older one took any connection as a window that
/// replaces the one before. One that says in its `hello` that it does not watch after
/// all is let go, and what runs in it stays unknown.
///
/// A holder says with each record when its states began (`entered`), and those times
/// are handed on as they are. One from before them says none: for its records the
/// watch takes the times itself, with the function a holder uses (`timed(after:now:)`),
/// from the reports it heard and this machine's clock, which is the holder's. It never
/// does so for the first report of a watch, which is no change it heard: what such a
/// holder's program was doing by then has no time, until its state changes. And it
/// hears only what such a holder tells, the last list of each of its terminal's reads,
/// where a holder that takes the times itself sees every report. So of several reports
/// in one read a state the program went into and left again has no time here; the
/// state it went back to keeps the time it had; and a record that was cleared and
/// reported again within that read keeps all of its times. Such a time can be too old.
/// Times taken here are this watch's alone: the next watch of the holder, after this
/// one was lost and may have missed a change, begins without them, and what its first
/// report says takes their place.
@MainActor
final class HolderStatusWatch {
    /// What the holder told.
    enum Heard: Equatable {
        /// What the program reports now: empty for nothing.
        case status([CatalogProgramStatus])

        case title(String)

        /// Which Zutto's window shows the session now, empty for none. An older
        /// holder never tells it.
        case window(String)

        /// The shell ended: by itself, with an exit status, or not (`normally`
        /// false), killed by a signal or never started.
        case shellEnded(normally: Bool)

        /// The shell said that it may be in another folder now, as its script does
        /// at each prompt: not which. A holder from before that never tells it.
        case directoryReported

        /// The holder ended, or let go of the watcher: nothing more is heard.
        case over
    }

    /// The holder it watches.
    let holder: HolderProcess

    private let transport: DescriptorTransport

    /// Dials the holder, and hands on what it tells from here on, then `over`.
    ///
    /// - Parameter wallClock: Says the moment by the wall clock, in milliseconds
    ///   since 1970, or `nil` when it is not known, for a holder that says no times. A
    ///   test hands in its own.
    /// - Returns: `nil` when nothing listens there now: nothing is heard.
    init?(
        holder: HolderProcess,
        log: SessionLog,
        wallClock: @escaping @Sendable () -> Int? = Platform.wallClockMilliseconds,
        heard: @escaping @MainActor (Heard) -> Void
    ) {
        let socket = holder.socket
        let descriptor: Int32

        do throws(SessionSocketError) {
            descriptor = try SessionSocket.connect(to: socket)
        } catch {
            log.notice("The holder on \(socket) could not be watched: \(error.message)")

            return nil
        }

        guard let transport = DescriptorTransport(socket: descriptor, log: log) else {
            return nil
        }

        self.holder = holder
        self.transport = transport

        transport.send(WireFrame.encoded(WindowRequest.hello(.watcher).frames))

        Task { [transport] in
            await Self.read(transport, of: socket, log: log, wallClock: wallClock, heard: heard)
            transport.close()
            heard(.over)
        }
    }

    /// Tells the holder the colors of the Zutto on this Mac, which it takes while no
    /// window is there, and only when they are other ones. A holder from before that
    /// ignores them, as anything a watcher sends but `close`.
    func restyle(with colors: WindowColors) {
        transport.send(WireFrame.encoded(WindowRequest.restyle(colors, ifChanged: true).frames))
    }

    /// Lets go of the holder: `over` follows.
    func cancel() {
        transport.close()
    }

    /// A record as the agent tells it, with the times it has.
    private static func status(_ record: RelayProgramStatus) -> CatalogProgramStatus {
        CatalogProgramStatus(id: record.id, state: record.state.rawValue, app: record.app, entered: record.enteredByName)
    }

    private static func read(
        _ transport: DescriptorTransport,
        of socket: String,
        log: SessionLog,
        wallClock: @Sendable () -> Int?,
        heard: @MainActor (Heard) -> Void
    ) async {
        var reader = WireFrameReader()
        var decoder = SessionEventDecoder()

        // What the program reported as it was handed on last, with its times: none
        // before the watch's first report.
        var told: [RelayProgramStatus]?

        for await chunk in transport.received {
            do throws(WireError) {
                for frame in try reader.read(chunk) {
                    switch try decoder.decode(frame) {
                    case .hello(let session):
                        guard WireHello.watcher.agreement(with: session)?.watches == true else {
                            log.notice("The holder on \(socket) takes no watcher: what runs in it is not known")

                            return
                        }

                    case .output(.programStatusChanged(let records)):
                        var timed = records

                        if let told {
                            timed = records.timed(after: told, now: wallClock())
                        }

                        told = timed
                        heard(.status(timed.map(Self.status)))

                    case .output(.titleChanged(let title)):
                        heard(.title(title))

                    case .window(let zutto):
                        heard(.window(zutto))

                    case .output(.shellExited(let code)):
                        heard(.shellEnded(normally: code != nil))

                    case .output(.shellFailedToStart):
                        heard(.shellEnded(normally: false))

                    case .output(.directoryReported):
                        heard(.directoryReported)

                    case .closed:
                        return

                    default:
                        break
                    }
                }
            } catch {
                log.error("The holder on \(socket) told its watcher what cannot be read: \(error.message)")

                return
            }
        }
    }
}
