import Foundation

public enum KeyDecision: Equatable {
    case pass
    case suppress
}

public struct KeyDebounceConfiguration: Equatable {
    public var chatterWindow: TimeInterval
    public var keyChatterWindows: [Int64: TimeInterval]
    public var stuckRecoveryWindow: TimeInterval

    public init(
        chatterWindow: TimeInterval = 0.035,
        keyChatterWindows: [Int64: TimeInterval] = [:],
        stuckRecoveryWindow: TimeInterval = 1.5
    ) {
        self.chatterWindow = max(0, chatterWindow)
        self.keyChatterWindows = keyChatterWindows.mapValues { max(0, $0) }
        self.stuckRecoveryWindow = max(0, stuckRecoveryWindow)
    }

    public func chatterWindow(for keyCode: Int64) -> TimeInterval {
        keyChatterWindows[keyCode] ?? chatterWindow
    }
}

public struct KeyDebounceFilter {
    public struct Statistics: Equatable {
        public var observedKeyDowns = 0
        public var suppressedKeyDowns = 0
        public var suppressedKeyUps = 0
        public var observedSpaceKeyDowns = 0
        public var suppressedSpaceKeyDowns = 0
    }

    private struct KeyState {
        var logicalDown = false
        var lastDownTimestamp: UInt64?
        var lastUpTimestamp: UInt64?
    }

    public var configuration: KeyDebounceConfiguration
    public private(set) var statistics = Statistics()

    private var states: [Int64: KeyState] = [:]

    public init(configuration: KeyDebounceConfiguration = KeyDebounceConfiguration()) {
        self.configuration = configuration
    }

    public mutating func reset() {
        states.removeAll(keepingCapacity: true)
        statistics = Statistics()
    }

    public mutating func process(
        keyCode: Int64,
        isKeyDown: Bool,
        isAutorepeat: Bool,
        timestampNanos: UInt64
    ) -> KeyDecision {
        var state = states[keyCode] ?? KeyState()
        if isKeyDown, keyCode == 49 {
            statistics.observedSpaceKeyDowns += 1
        }

        if let lastDownTimestamp = state.lastDownTimestamp, timestampNanos < lastDownTimestamp {
            state = KeyState()
        } else if let lastUpTimestamp = state.lastUpTimestamp, timestampNanos < lastUpTimestamp {
            state = KeyState()
        }

        let decision: KeyDecision
        if isKeyDown {
            decision = processKeyDown(
                &state,
                keyCode: keyCode,
                isAutorepeat: isAutorepeat,
                timestampNanos: timestampNanos
            )
        } else {
            decision = processKeyUp(&state, timestampNanos: timestampNanos)
        }
        if decision == .suppress, isKeyDown, keyCode == 49 {
            statistics.suppressedSpaceKeyDowns += 1
        }
        states[keyCode] = state
        return decision
    }

    private mutating func processKeyDown(
        _ state: inout KeyState,
        keyCode: Int64,
        isAutorepeat: Bool,
        timestampNanos: UInt64
    ) -> KeyDecision {
        statistics.observedKeyDowns += 1

        if isAutorepeat {
            state.logicalDown = true
            return .pass
        }

        if state.logicalDown {
            let isStale = state.lastDownTimestamp.map {
                elapsedNanos(from: $0, to: timestampNanos) >= stuckRecoveryNanos
            } ?? false
            if !isStale {
                statistics.suppressedKeyDowns += 1
                return .suppress
            }
        } else if let lastUpTimestamp = state.lastUpTimestamp,
                  elapsedNanos(from: lastUpTimestamp, to: timestampNanos) < chatterWindowNanos(for: keyCode) {
            statistics.suppressedKeyDowns += 1
            return .suppress
        }

        state.logicalDown = true
        state.lastDownTimestamp = timestampNanos
        return .pass
    }

    private mutating func processKeyUp(_ state: inout KeyState, timestampNanos: UInt64) -> KeyDecision {
        guard state.logicalDown else {
            statistics.suppressedKeyUps += 1
            return .suppress
        }

        state.logicalDown = false
        state.lastUpTimestamp = timestampNanos
        return .pass
    }

    private var stuckRecoveryNanos: UInt64 {
        nanoseconds(from: configuration.stuckRecoveryWindow)
    }

    private func chatterWindowNanos(for keyCode: Int64) -> UInt64 {
        nanoseconds(from: configuration.chatterWindow(for: keyCode))
    }

    private func nanoseconds(from interval: TimeInterval) -> UInt64 {
        guard interval > 0 else { return 0 }
        return UInt64(interval * 1_000_000_000)
    }

    private func elapsedNanos(from start: UInt64, to end: UInt64) -> UInt64 {
        end >= start ? end - start : 0
    }
}
