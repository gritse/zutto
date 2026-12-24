//
//  AgentLine+Reading.swift
//  Zutto
//

import ZuttoProtocol

extension AgentLine {
    /// The lines an agent sends on a connection after its answer to `hello`, read in
    /// a task of its own until the connection ends, which this end then closes too.
    /// A line that cannot be read is skipped; one that is too long ends the
    /// connection, as the lines after it cannot be told apart.
    ///
    /// - Parameter ending: Asked once the connection ended, for why, by whoever
    ///   knows more of that end than the bytes say: the lines then end with it
    ///   (`ended`). Without it, or when it says `nil`, they end with nothing.
    public static func lines(
        of transport: any WireTransport,
        ending: (@MainActor () async -> CatalogTrouble?)? = nil
    ) -> AsyncStream<AgentLine> {
        let (lines, continuation) = AsyncStream.makeStream(of: AgentLine.self)

        Task {
            var reader = DaemonLineReader(transport.received, maxLength: DaemonLineReader.longLength)

            while case .line(let line) = await reader.next() {
                if let read = AgentLine(line) {
                    continuation.yield(read)
                }
            }

            transport.close()

            if let trouble = await ending?() {
                continuation.yield(.ended(trouble))
            }

            continuation.finish()
        }

        return lines
    }
}
