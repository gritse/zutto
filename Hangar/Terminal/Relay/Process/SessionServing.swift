//
//  SessionServing.swift
//  Hangar
//

/// What a session that is being served is made of, for the steps of serving it and of
/// ending it to be handed in one piece: its socket, its end of the protocol, the
/// session side, how long it waits, its log, and what happens to it.
nonisolated struct SessionServing: Sendable {
    let listener: SessionListener
    let server: SessionServer
    let session: RelaySession

    /// How long the session waits for what decides its life.
    let times: SessionTimes

    let log: SessionLog

    /// What happens to the session, in the order it happened. One reader takes it.
    let happenings: AsyncStream<SessionHappening>

    /// Where whatever notices something says so.
    let happened: AsyncStream<SessionHappening>.Continuation

    /// Accepts the connections that wait, where the shell is started
    /// (`SessionListener`).
    func acceptWaiting() async -> [Int32] {
        await server.withoutForking { [listener] in
            listener.acceptWaiting()
        }
    }

    /// Makes the socket again if its file is gone, where the shell is started.
    func restoreSocketIfLost() async {
        _ = await server.withoutForking { [listener] in
            listener.restoreIfLost()
        }
    }

    /// Tells that something is due, once, after a while. Cancelling the task takes
    /// it back.
    func after(_ time: Duration, tell happening: SessionHappening) -> Task<Void, Never> {
        Task { [happened] in
            do {
                try await Task.sleep(for: time)
            } catch {
                return
            }

            happened.yield(happening)
        }
    }

    /// Tells that something is due, again and again, until the task is cancelled.
    func every(_ time: Duration, tolerance: Duration, tell happening: SessionHappening) -> Task<Void, Never> {
        Task { [happened] in
            while true {
                do {
                    try await Task.sleep(for: time, tolerance: tolerance)
                } catch {
                    return
                }

                happened.yield(happening)
            }
        }
    }
}
