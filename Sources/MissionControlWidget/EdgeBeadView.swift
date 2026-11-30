import SwiftUI
import MissionCore

/// A bead of light with a short fading tail that runs once along the tab's edge when something happens
/// (the same touch as Smart Corner's tab). It only animates for its 1.4 seconds.
struct EdgeBeadView<S: Shape>: View {
    var start: Date?
    var shape: S
    var animate = true
    /// When the run on screen began (a moment that arrived while the tab was hidden runs once it's back).
    @State private var runFrom: Date?
    /// The moment already shown, so it never runs twice.
    @State private var shown: Date?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        // A real view always sits here, so the task below runs even while nothing is drawn.
        Color.clear
            .overlay {
                if let from = runFrom {
                    TimelineView(.animation(minimumInterval: 1.0 / 60)) { ctx in
                        if let b = EdgeBead.progress(since: ctx.date.timeIntervalSince(from)) { bead(at: b.at, brightness: b.brightness) }
                    }
                } else if Dusk.snapshotMode, let start, let b = EdgeBead.progress(since: Date().timeIntervalSince(start)) {
                    bead(at: b.at, brightness: b.brightness)
                }
            }
            .allowsHitTesting(false)
            .accessibilityHidden(true)
            .task(id: TaskKey(start: start, animate: animate && !reduceMotion)) {
                guard let start, start != shown, animate, !reduceMotion, !Dusk.snapshotMode else { return }
                let age = Date().timeIntervalSince(start)
                // Missed while hidden: still worth showing for a minute afterwards.
                guard age >= 0, age < 60 else { return }
                let from = age < EdgeBead.lasts ? start : Date()
                shown = start
                runFrom = from
                do {
                    try await Task.sleep(nanoseconds: UInt64((EdgeBead.lasts - Date().timeIntervalSince(from) + 0.1) * 1_000_000_000))
                } catch {
                    return   // a newer moment took over; it clears the run itself
                }
                runFrom = nil
            }
    }

    struct TaskKey: Equatable { var start: Date?; var animate: Bool }

    func bead(at a: Double, brightness: Double) -> some View {
        let tail = 0.06, head = 0.012
        let to = tail + a * (1 - tail)
        let colour = Color(red: 1, green: 0.886, blue: 0.651)
        return ZStack {
            shape.trim(from: to - tail, to: to - head * 2).stroke(colour.opacity(0.35), style: StrokeStyle(lineWidth: 0.9, lineCap: .round))
            shape.trim(from: to - head * 2, to: to - head).stroke(colour.opacity(0.7), style: StrokeStyle(lineWidth: 1.3, lineCap: .round))
            shape.trim(from: to - head, to: to).stroke(Color.white, style: StrokeStyle(lineWidth: 1.8, lineCap: .round))
        }
        .shadow(color: Dusk.amber.opacity(0.95), radius: 1.8)
        .opacity(brightness)
    }
}
