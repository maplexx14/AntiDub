import XCTest
@testable import AntiDubCore

final class KeyDebounceFilterTests: XCTestCase {
    private let millisecond: UInt64 = 1_000_000

    func testNormalDownAndUpPass() {
        var filter = KeyDebounceFilter()

        XCTAssertEqual(
            filter.process(keyCode: 0, isKeyDown: true, isAutorepeat: false, timestampNanos: 0),
            .pass
        )
        XCTAssertEqual(
            filter.process(keyCode: 0, isKeyDown: false, isAutorepeat: false, timestampNanos: 80 * millisecond),
            .pass
        )
    }

    func testChatterDuplicateIsSuppressedWithItsKeyUp() {
        var filter = KeyDebounceFilter()

        XCTAssertEqual(
            filter.process(keyCode: 0, isKeyDown: true, isAutorepeat: false, timestampNanos: 0),
            .pass
        )
        XCTAssertEqual(
            filter.process(keyCode: 0, isKeyDown: false, isAutorepeat: false, timestampNanos: 10 * millisecond),
            .pass
        )
        XCTAssertEqual(
            filter.process(keyCode: 0, isKeyDown: true, isAutorepeat: false, timestampNanos: 22 * millisecond),
            .suppress
        )
        XCTAssertEqual(
            filter.process(keyCode: 0, isKeyDown: false, isAutorepeat: false, timestampNanos: 30 * millisecond),
            .suppress
        )
    }

    func testNextDeliberatePressPassesAfterThreshold() {
        var filter = KeyDebounceFilter()

        XCTAssertEqual(
            filter.process(keyCode: 0, isKeyDown: true, isAutorepeat: false, timestampNanos: 0),
            .pass
        )
        XCTAssertEqual(
            filter.process(keyCode: 0, isKeyDown: false, isAutorepeat: false, timestampNanos: 10 * millisecond),
            .pass
        )
        XCTAssertEqual(
            filter.process(keyCode: 0, isKeyDown: true, isAutorepeat: false, timestampNanos: 50 * millisecond),
            .pass
        )
        XCTAssertEqual(
            filter.process(keyCode: 0, isKeyDown: false, isAutorepeat: false, timestampNanos: 100 * millisecond),
            .pass
        )
    }

    func testChatterDownWhileHeldIsSuppressed() {
        var filter = KeyDebounceFilter()

        XCTAssertEqual(
            filter.process(keyCode: 1, isKeyDown: true, isAutorepeat: false, timestampNanos: 0),
            .pass
        )
        XCTAssertEqual(
            filter.process(keyCode: 1, isKeyDown: true, isAutorepeat: false, timestampNanos: 5 * millisecond),
            .suppress
        )
        XCTAssertEqual(
            filter.process(keyCode: 1, isKeyDown: true, isAutorepeat: true, timestampNanos: 20 * millisecond),
            .pass
        )
    }

    func testKeyRepeatPassesWithoutChangingLogicalState() {
        var filter = KeyDebounceFilter()

        XCTAssertEqual(
            filter.process(keyCode: 2, isKeyDown: true, isAutorepeat: false, timestampNanos: 0),
            .pass
        )
        XCTAssertEqual(
            filter.process(keyCode: 2, isKeyDown: true, isAutorepeat: true, timestampNanos: 500 * millisecond),
            .pass
        )
        XCTAssertEqual(
            filter.process(keyCode: 2, isKeyDown: false, isAutorepeat: false, timestampNanos: 540 * millisecond),
            .pass
        )
    }

    func testLateDuplicateWhileHeldIsSuppressedEvenAfterWindow() {
        var filter = KeyDebounceFilter()

        XCTAssertEqual(
            filter.process(keyCode: 0, isKeyDown: true, isAutorepeat: false, timestampNanos: 0),
            .pass
        )
        XCTAssertEqual(
            filter.process(keyCode: 0, isKeyDown: true, isAutorepeat: false, timestampNanos: 80 * millisecond),
            .suppress
        )
    }

    func testPerKeyWindowSuppressesLongerSpaceChatter() {
        let configuration = KeyDebounceConfiguration(
            chatterWindow: 0.035,
            keyChatterWindows: [49: 0.070]
        )
        var filter = KeyDebounceFilter(configuration: configuration)

        XCTAssertEqual(
            filter.process(keyCode: 49, isKeyDown: true, isAutorepeat: false, timestampNanos: 0),
            .pass
        )
        XCTAssertEqual(
            filter.process(keyCode: 49, isKeyDown: false, isAutorepeat: false, timestampNanos: 10 * millisecond),
            .pass
        )
        XCTAssertEqual(
            filter.process(keyCode: 49, isKeyDown: true, isAutorepeat: false, timestampNanos: 60 * millisecond),
            .suppress
        )
        XCTAssertEqual(
            filter.process(keyCode: 49, isKeyDown: false, isAutorepeat: false, timestampNanos: 65 * millisecond),
            .suppress
        )
        XCTAssertEqual(
            filter.process(keyCode: 49, isKeyDown: true, isAutorepeat: false, timestampNanos: 90 * millisecond),
            .pass
        )
    }

    func testKeysAreTrackedIndependently() {
        var filter = KeyDebounceFilter()

        XCTAssertEqual(
            filter.process(keyCode: 10, isKeyDown: true, isAutorepeat: false, timestampNanos: 0),
            .pass
        )
        XCTAssertEqual(
            filter.process(keyCode: 11, isKeyDown: true, isAutorepeat: false, timestampNanos: 1 * millisecond),
            .pass
        )
    }

    func testStatisticsCountSuppressedEvents() {
        var filter = KeyDebounceFilter()

        _ = filter.process(keyCode: 0, isKeyDown: true, isAutorepeat: false, timestampNanos: 0)
        _ = filter.process(keyCode: 0, isKeyDown: false, isAutorepeat: false, timestampNanos: 5 * millisecond)
        _ = filter.process(keyCode: 0, isKeyDown: true, isAutorepeat: false, timestampNanos: 10 * millisecond)
        _ = filter.process(keyCode: 0, isKeyDown: false, isAutorepeat: false, timestampNanos: 15 * millisecond)

        XCTAssertEqual(filter.statistics.observedKeyDowns, 2)
        XCTAssertEqual(filter.statistics.suppressedKeyDowns, 1)
        XCTAssertEqual(filter.statistics.suppressedKeyUps, 1)
    }
}
