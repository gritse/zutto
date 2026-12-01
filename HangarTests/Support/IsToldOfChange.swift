//
//  IsToldOfChange.swift
//  HangarTests
//

import Observation
import Synchronization

/// Whether whoever read `value`, the way a view reads it in its body, is told that it
/// changed by what `change` does. A view that is told draws again.
@MainActor
func isToldOfChange<Value>(to value: @autoclosure () -> Value, by change: () -> Void) -> Bool {
    let wasTold = Mutex(false)

    withObservationTracking {
        _ = value()
    } onChange: {
        wasTold.withLock { $0 = true }
    }

    change()

    return wasTold.withLock { $0 }
}
