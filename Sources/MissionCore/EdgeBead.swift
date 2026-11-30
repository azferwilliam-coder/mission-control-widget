import Foundation

/// The bead of light that runs once along the tab's edge when something happens (shared with Smart Corner).
public enum EdgeBead {
    /// How long one run takes.
    public static let lasts: TimeInterval = 1.4

    /// How far along the edge the bead is (0 to 1) and how bright, or nil when it isn't running.
    public static func progress(since: TimeInterval) -> (at: Double, brightness: Double)? {
        guard since >= 0, since < lasts else { return nil }
        let k = since / lasts
        return (k, sin(.pi * k))
    }

    /// A meeting is ten minutes away (or less, if the widget has only just started): the key of the first
    /// such meeting not run for yet, so it runs once per meeting, even while another meeting is on.
    public static func meetingSoon(_ items: [CalendarItem], now: Date, shown: Set<String>) -> String? {
        items.filter { e in
            let left = e.start.timeIntervalSince(now)
            return !e.isAllDay && !e.isCancelled && left > 0 && left <= 600
        }
        .sorted { $0.start < $1.start }
        .map(key)
        .first { !shown.contains($0) }
    }

    public static func key(_ e: CalendarItem) -> String { "\(e.title)|\(e.start.timeIntervalSinceReferenceDate)" }
}
