import XCTest
@testable import MissionCore

final class EdgeBeadTests: XCTestCase {
    func testProgress() {
        XCTAssertNil(EdgeBead.progress(since: 1.5))
        XCTAssertEqual(EdgeBead.progress(since: 0.35)!.at, 0.25, accuracy: 1e-9)
    }

    func testMeetingSoonOncePerEvent() {
        let now = Date(timeIntervalSinceReferenceDate: 50_000)
        let e = CalendarItem(title: "CPD Review", start: now.addingTimeInterval(9 * 60), end: now.addingTimeInterval(3600), isAllDay: false)
        let key = EdgeBead.meetingSoon([e], now: now, shown: [])
        XCTAssertEqual(key, EdgeBead.key(e))
        XCTAssertNil(EdgeBead.meetingSoon([e], now: now.addingTimeInterval(30), shown: [key!]))
        XCTAssertNil(EdgeBead.meetingSoon([e], now: now.addingTimeInterval(-120), shown: []), "eleven minutes away")
        XCTAssertNil(EdgeBead.meetingSoon([e], now: now.addingTimeInterval(9 * 60 + 1), shown: []), "already started")
        XCTAssertNil(EdgeBead.meetingSoon([], now: now, shown: []))
        var allDay = e; allDay.isAllDay = true
        XCTAssertNil(EdgeBead.meetingSoon([allDay], now: now, shown: []))
        var cancelled = e; cancelled.isCancelled = true
        XCTAssertNil(EdgeBead.meetingSoon([cancelled], now: now, shown: []))
        // Back to back: the next meeting still gets its bead while the current one is on.
        let current = CalendarItem(title: "Class", start: now.addingTimeInterval(-3000), end: now.addingTimeInterval(9 * 60), isAllDay: false)
        XCTAssertEqual(EdgeBead.meetingSoon([current, e], now: now, shown: []), EdgeBead.key(e))
        // Just started the widget five minutes before a meeting: it runs then.
        XCTAssertNotNil(EdgeBead.meetingSoon([e], now: now.addingTimeInterval(4 * 60), shown: []))
    }
}
