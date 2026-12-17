//
//  DaemonCatalog+Connections.swift
//  Zutto Agent
//

import Foundation
import ZuttoRelay

// The connections to the agent's socket, each served in a task of its own, up to a
// limit, and what they wrote waited for before the daemon ends.

extension DaemonCatalog {
    /// Serves every connection that waits, each in a task of its own, up to the
    /// most it serves at once: one more is closed at once.
    func acceptWaiting() {
        for descriptor in listener.acceptWaiting() {
            guard connections.count < limits.connections else {
                log.error("A connection to the catalog was refused: \(limits.connections) are served already")
                Platform.close(descriptor)

                continue
            }

            guard let transport = DescriptorTransport(socket: descriptor, sendLimit: limits.sendLimit, log: log) else {
                continue
            }

            let connection = CatalogConnection(transport, keeper: keeper, hello: hello)
            let key = ObjectIdentifier(connection)

            connections[key] = connection

            connection.retire = { [weak self] request in
                await self?.retire(request, asker: key) ?? .handingOver(id: request.id)
            }

            connection.whenRetired = { [weak self] in
                self?.handOver.yield()
            }

            connection.logout = logout

            Task {
                await connection.serve(helloTime: limits.helloTime, backlog: limits.backlog)

                self.connections[key] = nil
            }
        }
    }

    /// Waits a while for what the connections were sent when the catalog was
    /// handed over, `retiring` and the answers, to leave: the daemon ends after it.
    func drainLeaving() async {
        let leaving = leaving

        _ = await TimeLimit.result(within: limits.drain) {
            for connection in leaving {
                await connection.drained()
            }

            return true
        }
    }
}
