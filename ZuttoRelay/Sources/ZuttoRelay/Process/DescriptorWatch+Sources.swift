//
//  DescriptorWatch+Sources.swift
//  Zutto
//

import Dispatch
import Foundation
import Synchronization

nonisolated extension DescriptorWatch {
    /// The sources on the descriptor, and what closes it. It is apart from the
    /// watch because a source holds it until that source has stopped, which is
    /// later than the watch may be let go of.
    final class Sources: Sendable {
        struct State {
            var reading: (any DispatchSourceProtocol)?
            var writing: (any DispatchSourceProtocol)?

            /// How many sources were told to stop and have not said that they did.
            var stopping = 0

            var isClosed = false
        }

        let descriptor: Int32
        let state = Mutex(State())

        init(_ descriptor: Int32) {
            self.descriptor = descriptor
        }

        /// Replaces the source of one direction with one that calls the handler,
        /// or with none.
        func watch(_ direction: WritableKeyPath<State, (any DispatchSourceProtocol)?>, with handler: (@Sendable () -> Void)?) {
            state.withLock { state in
                if let old = state[keyPath: direction] {
                    state.stopping += 1
                    state[keyPath: direction] = nil

                    old.cancel()
                }

                guard let handler, !state.isClosed else {
                    return
                }

                let source = makeSource(for: direction)

                source.setEventHandler {
                    handler()
                }

                source.setCancelHandler { [self] in
                    stopped()
                }

                source.activate()

                state[keyPath: direction] = source
            }
        }

        /// A source on the descriptor for one direction, not yet active.
        private func makeSource(for direction: WritableKeyPath<State, (any DispatchSourceProtocol)?>) -> any DispatchSourceProtocol {
            if direction == \State.reading {
                return DispatchSource.makeReadSource(fileDescriptor: descriptor)
            }

            return DispatchSource.makeWriteSource(fileDescriptor: descriptor)
        }

        /// Stops both sources, and closes the descriptor once they have stopped:
        /// here, when none was watching.
        func close() {
            let isFree = state.withLock { state -> Bool in
                guard !state.isClosed else {
                    return false
                }

                state.isClosed = true

                for direction in [\State.reading, \State.writing] {
                    guard let source = state[keyPath: direction] else {
                        continue
                    }

                    state.stopping += 1
                    state[keyPath: direction] = nil

                    source.cancel()
                }

                return state.stopping == 0
            }

            if isFree {
                Platform.close(descriptor)
            }
        }

        /// A source has stopped. The last one of a watch that was closed closes the
        /// descriptor.
        private func stopped() {
            let isFree = state.withLock { state -> Bool in
                state.stopping -= 1

                return state.isClosed && state.stopping == 0
            }

            if isFree {
                Platform.close(descriptor)
            }
        }
    }
}
