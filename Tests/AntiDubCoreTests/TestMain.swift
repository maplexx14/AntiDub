import Foundation
@testable import AntiDubCore

private var failures: [String] = []

private func expect(
    _ actual: KeyDecision,
    _ expected: KeyDecision,
    _ message: String,
    file: StaticString = #file,
    line: UInt = #line
) {
    if actual != expected {
        failures.append("\(file):\(line): \(message): expected \(expected), got \(actual)")
    }
}

private func expect(
    _ actual: Int,
    _ expected: Int,
    _ message: String,
    file: StaticString = #file,
    line: UInt = #line
) {
    if actual != expected {
        failures.append("\(file):\(line): \(message): expected \(expected), got \(actual)")
    }
}

private let millisecond: UInt64 = 1_000_000

private func runTests() {
    do {
        var filter = KeyDebounceFilter()
        expect(
            filter.process(keyCode: 0, isKeyDown: true, isAutorepeat: false, timestampNanos: 0),
            .pass,
            "normal key down"
        )
        expect(
            filter.process(keyCode: 0, isKeyDown: false, isAutorepeat: false, timestampNanos: 80 * millisecond),
            .pass,
            "normal key up"
        )
    }

    do {
        var filter = KeyDebounceFilter()
        expect(filter.process(keyCode: 0, isKeyDown: true, isAutorepeat: false, timestampNanos: 0), .pass, "first down")
        expect(filter.process(keyCode: 0, isKeyDown: false, isAutorepeat: false, timestampNanos: 10 * millisecond), .pass, "first up")
        expect(filter.process(keyCode: 0, isKeyDown: true, isAutorepeat: false, timestampNanos: 22 * millisecond), .suppress, "chatter down")
        expect(filter.process(keyCode: 0, isKeyDown: false, isAutorepeat: false, timestampNanos: 30 * millisecond), .suppress, "chatter up")
    }

    do {
        var filter = KeyDebounceFilter()
        expect(filter.process(keyCode: 0, isKeyDown: true, isAutorepeat: false, timestampNanos: 0), .pass, "first down")
        expect(filter.process(keyCode: 0, isKeyDown: false, isAutorepeat: false, timestampNanos: 10 * millisecond), .pass, "first up")
        expect(filter.process(keyCode: 0, isKeyDown: true, isAutorepeat: false, timestampNanos: 50 * millisecond), .pass, "next deliberate down")
        expect(filter.process(keyCode: 0, isKeyDown: false, isAutorepeat: false, timestampNanos: 100 * millisecond), .pass, "next deliberate up")
    }

    do {
        var filter = KeyDebounceFilter()
        expect(filter.process(keyCode: 1, isKeyDown: true, isAutorepeat: false, timestampNanos: 0), .pass, "held down")
        expect(filter.process(keyCode: 1, isKeyDown: true, isAutorepeat: false, timestampNanos: 5 * millisecond), .suppress, "chatter while held")
        expect(filter.process(keyCode: 1, isKeyDown: true, isAutorepeat: true, timestampNanos: 20 * millisecond), .pass, "autorepeat")
    }

    do {
        var filter = KeyDebounceFilter()
        expect(filter.process(keyCode: 1, isKeyDown: true, isAutorepeat: false, timestampNanos: 0), .pass, "held down")
        expect(filter.process(keyCode: 1, isKeyDown: true, isAutorepeat: false, timestampNanos: 80 * millisecond), .suppress, "late chatter while still held")
    }

    do {
        let configuration = KeyDebounceConfiguration(
            chatterWindow: 0.035,
            keyChatterWindows: [49: 0.070]
        )
        var filter = KeyDebounceFilter(configuration: configuration)
        expect(filter.process(keyCode: 49, isKeyDown: true, isAutorepeat: false, timestampNanos: 0), .pass, "space first down")
        expect(filter.process(keyCode: 49, isKeyDown: false, isAutorepeat: false, timestampNanos: 10 * millisecond), .pass, "space first up")
        expect(filter.process(keyCode: 49, isKeyDown: true, isAutorepeat: false, timestampNanos: 60 * millisecond), .suppress, "space chatter inside 70ms")
        expect(filter.process(keyCode: 49, isKeyDown: false, isAutorepeat: false, timestampNanos: 65 * millisecond), .suppress, "space chatter up")
        expect(filter.process(keyCode: 49, isKeyDown: true, isAutorepeat: false, timestampNanos: 90 * millisecond), .pass, "space deliberate down after 70ms")
    }

    do {
        let configuration = KeyDebounceConfiguration(
            chatterWindow: 0.035,
            keyChatterWindows: [49: 0.070]
        )
        var filter = KeyDebounceFilter(configuration: configuration)
        expect(filter.process(keyCode: 49, isKeyDown: true, isAutorepeat: false, timestampNanos: 0), .pass, "space down")
        expect(filter.process(keyCode: 49, isKeyDown: true, isAutorepeat: false, timestampNanos: 80 * millisecond), .suppress, "space chatter while held")
        expect(filter.process(keyCode: 49, isKeyDown: true, isAutorepeat: true, timestampNanos: 400 * millisecond), .pass, "space autorepeat")
    }

    do {
        var filter = KeyDebounceFilter()
        expect(filter.process(keyCode: 2, isKeyDown: true, isAutorepeat: false, timestampNanos: 0), .pass, "down")
        expect(filter.process(keyCode: 2, isKeyDown: true, isAutorepeat: true, timestampNanos: 500 * millisecond), .pass, "repeat")
        expect(filter.process(keyCode: 2, isKeyDown: false, isAutorepeat: false, timestampNanos: 540 * millisecond), .pass, "up after repeat")
    }

    do {
        var filter = KeyDebounceFilter()
        expect(filter.process(keyCode: 10, isKeyDown: true, isAutorepeat: false, timestampNanos: 0), .pass, "key A")
        expect(filter.process(keyCode: 11, isKeyDown: true, isAutorepeat: false, timestampNanos: 1 * millisecond), .pass, "key B")
    }

    do {
        var filter = KeyDebounceFilter()
        _ = filter.process(keyCode: 0, isKeyDown: true, isAutorepeat: false, timestampNanos: 0)
        _ = filter.process(keyCode: 0, isKeyDown: false, isAutorepeat: false, timestampNanos: 5 * millisecond)
        _ = filter.process(keyCode: 0, isKeyDown: true, isAutorepeat: false, timestampNanos: 10 * millisecond)
        _ = filter.process(keyCode: 0, isKeyDown: false, isAutorepeat: false, timestampNanos: 15 * millisecond)
        expect(filter.statistics.observedKeyDowns, 2, "observed down count")
        expect(filter.statistics.suppressedKeyDowns, 1, "suppressed down count")
        expect(filter.statistics.suppressedKeyUps, 1, "suppressed up count")
    }

    if failures.isEmpty {
        print("All AntiDubCore tests passed")
    } else {
        failures.forEach { print($0) }
        exit(1)
    }
}

runTests()
