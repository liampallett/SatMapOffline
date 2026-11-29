//
//  TripCard.swift
//  SatMapOffline
//

import SwiftUI
import CoreLocation

/// Trip mode's card: trip coverage, a timeline strip showing when each constellation has
/// signal, and a scrubber (with play) that moves the whole map through the trip.
struct TripCard: View {
    let trip: Trip
    let coverage: [Constellation: Double]
    let timelines: [Constellation: [Bool]]
    let scanRange: DateInterval?
    /// Enabled constellations, in display order.
    let constellations: [Constellation]
    /// Enabled satellites and the pin, for exact checks between the timeline's samples.
    let satellites: [TrackedSatellite]
    let pin: CLLocationCoordinate2D
    @Binding var timeOffset: TimeInterval
    let onClearPin: () -> Void

    @State private var isPlaying = false
    /// Playback speed multiplier, toggled 1× / 2×.
    @State private var speed: Double = 1
    /// Set while replaying a blackout from the jump button: playback runs at 1 min/s
    /// and pauses when this moment (the end of the blackout) is reached.
    @State private var replayUntil: Date?

    /// Playback speed: 15 minutes of trip per second of real time (a 2-day trip takes ~3 min).
    private let tripSecondsPerSecond: TimeInterval = 900
    /// Playback speed inside a blackout: one minute of trip per second.
    private let blackoutSecondsPerSecond: TimeInterval = 60

    /// The moment the map is showing.
    private var shownDate: Date { Date().addingTimeInterval(timeOffset) }

    /// Slider position: seconds into the trip. Setting it moves the map's clock.
    private var progress: Binding<TimeInterval> {
        Binding(
            get: { min(max(shownDate.timeIntervalSince(trip.start), 0), trip.duration) },
            set: { timeOffset = trip.start.addingTimeInterval($0).timeIntervalSinceNow }
        )
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            // Trip coverage, as before
            HStack(spacing: 10) {
                Text("Trip").foregroundStyle(.secondary)
                ForEach(constellations, id: \.self) { constellation in
                    if let value = coverage[constellation] {
                        Text("\(constellation.name) \(value.formatted(.percent.precision(.fractionLength(0))))")
                            .foregroundStyle(constellation.color)
                    }
                }
                Spacer()
                Button { onClearPin() } label: {
                    Image(systemName: "mappin.slash")
                        .foregroundStyle(.white)
                }
            }

            // The moment being shown, and who has signal then
            VStack(alignment: .leading, spacing: 2) {
                Text(shownDate.formatted(.dateTime.weekday(.abbreviated).day().month(.abbreviated).hour().minute()))
                    .font(.subheadline.bold())
                // Only mention constellations that are missing at this moment.
                if shownDate >= trip.start, let dropouts = statusLine(at: shownDate) {
                    Text(dropouts)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
            }

            timelineStrip

            HStack(spacing: 12) {
                Button {
                    replayUntil = nil
                    if !isPlaying && progress.wrappedValue >= trip.duration { progress.wrappedValue = 0 }
                    isPlaying.toggle()
                } label: {
                    Image(systemName: isPlaying ? "pause.fill" : "play.fill")
                        .foregroundStyle(.white)
                        .frame(width: 28)
                }
                // Grabbing the scrubber cancels a blackout replay.
                Slider(value: progress, in: 0...max(trip.duration, 1)) { editing in
                    if editing { replayUntil = nil }
                }
                Button {
                    speed = speed == 1 ? 2 : 1
                } label: {
                    Text(speed == 1 ? "1×" : "2×")
                        .font(.subheadline.monospacedDigit().bold())
                        .foregroundStyle(.white)
                        .frame(width: 32)
                }
                Button {
                    if let gap = nextGap.map(refined) {
                        // Start a minute before the drop, play it slowly, pause when it ends.
                        progress.wrappedValue = max(0, gap.interval.start.timeIntervalSince(trip.start) - 60)
                        replayUntil = gap.interval.end
                        isPlaying = true
                    }
                } label: {
                    Image(systemName: "forward.end.fill")
                        .foregroundStyle(.white)
                        .frame(width: 28)
                }
                .disabled(nextGap == nil)
                .opacity(nextGap == nil ? 0.4 : 1)
            }

            Text(gapsSummary)
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .padding(.horizontal, 8)
        .padding(.top, 4)
        .frame(maxWidth: .infinity, alignment: .leading)
        // Playback: advance the clock ~30 times a second until the end of the trip.
        .task(id: isPlaying) {
            guard isPlaying else { return }
            while !Task.isCancelled {
                try? await Task.sleep(for: .milliseconds(33))
                // Blackout replay runs at a minute per second; normal playback at the usual rate.
                let rate = replayUntil == nil ? tripSecondsPerSecond : blackoutSecondsPerSecond
                let next = progress.wrappedValue + rate * speed * 0.033
                if next >= trip.duration {
                    progress.wrappedValue = trip.duration
                    isPlaying = false
                    replayUntil = nil
                    break
                }
                if let end = replayUntil, trip.start.addingTimeInterval(next) >= end {
                    progress.wrappedValue = end.timeIntervalSince(trip.start)
                    isPlaying = false
                    replayUntil = nil
                    break
                }
                progress.wrappedValue = next
            }
        }
    }

    // MARK: Timeline strip

    /// One thin row per constellation: coloured where there's signal, dark where there isn't,
    /// with a white playhead at the shown moment.
    private var timelineStrip: some View {
        let rowHeight: CGFloat = 6
        let gap: CGFloat = 3
        let rows = constellations.filter { timelines[$0] != nil }

        return Canvas { ctx, size in
            for (r, constellation) in rows.enumerated() {
                guard let timeline = timelines[constellation], !timeline.isEmpty else { continue }
                let y = CGFloat(r) * (rowHeight + gap)
                let cell = size.width / CGFloat(timeline.count)

                ctx.fill(Path(CGRect(x: 0, y: y, width: size.width, height: rowHeight)),
                         with: .color(.black.opacity(0.35)))

                // Draw each run of covered steps as one rectangle.
                var runStart: Int?
                for i in 0...timeline.count {
                    let covered = i < timeline.count && timeline[i]
                    if covered, runStart == nil { runStart = i }
                    if !covered, let start = runStart {
                        ctx.fill(Path(CGRect(x: CGFloat(start) * cell, y: y,
                                             width: CGFloat(i - start) * cell, height: rowHeight)),
                                 with: .color(constellation.color))
                        runStart = nil
                    }
                }
            }

            // Playhead
            let x = size.width * progress.wrappedValue / max(trip.duration, 1)
            ctx.fill(Path(CGRect(x: x - 1, y: 0, width: 2, height: size.height)), with: .color(.white))
        }
        .frame(height: CGFloat(max(rows.count, 1)) * (rowHeight + gap) - gap)
    }

    // MARK: Helpers

    /// Index into a timeline for a moment in the scanned range.
    private func index(of date: Date, in timeline: [Bool]) -> Int? {
        guard let range = scanRange, !timeline.isEmpty, range.duration > 0 else { return nil }
        let fraction = date.timeIntervalSince(range.start) / range.duration
        guard fraction >= 0, fraction < 1 else { return nil }
        return min(Int(fraction * Double(timeline.count)), timeline.count - 1)
    }

    /// The moment a timeline index represents.
    private func date(of index: Int, in timeline: [Bool]) -> Date {
        guard let range = scanRange else { return trip.start }
        return range.start.addingTimeInterval(range.duration * Double(index) / Double(timeline.count))
    }

    /// Constellations with no signal at this moment, e.g. "No Globalstar until 03:22".
    /// nil when everything has signal.
    private func statusLine(at date: Date) -> String? {
        let parts = constellations.compactMap { constellation -> String? in
            guard let timeline = timelines[constellation], let i = index(of: date, in: timeline) else { return nil }
            // The timeline is sampled every few minutes, so check this exact moment live.
            if covered(constellation, at: date) { return nil }
            if let next = timeline[(i + 1)...].firstIndex(of: true) {
                let back = edge(of: constellation, from: date, to: self.date(of: next, in: timeline))
                return "No \(constellation.name) until \(back.formatted(date: .omitted, time: .shortened))"
            }
            return "No \(constellation.name) for the rest of the trip"
        }
        return parts.isEmpty ? nil : parts.joined(separator: " · ")
    }

    /// The next blackout to jump to. Looks 90s ahead so a second tap doesn't land on the
    /// blackout we just jumped to (we park 60s before it).
    private var nextGap: (constellation: Constellation, interval: DateInterval)? {
        nextGap(after: shownDate.addingTimeInterval(90))
    }

    /// Live check for one constellation at the pin.
    private func covered(_ constellation: Constellation, at date: Date) -> Bool {
        isCovered(by: satellites.filter { $0.constellation == constellation },
                  lat: pin.latitude, lon: pin.longitude, at: date)
    }

    /// Finds the moment coverage changes between two dates (to ~5s) by halving the
    /// interval, given coverage differs at each end. Turns the timeline's few-minute
    /// samples into exact edges.
    private func edge(of constellation: Constellation, from: Date, to: Date) -> Date {
        let startState = covered(constellation, at: from)
        var lo = from, hi = to
        while hi.timeIntervalSince(lo) > 5 {
            let mid = lo.addingTimeInterval(hi.timeIntervalSince(lo) / 2)
            if covered(constellation, at: mid) == startState { lo = mid } else { hi = mid }
        }
        return hi
    }

    /// Sharpens a gap found on the timeline to the exact drop and return times.
    /// The sample before the gap is covered and the one after is covered again, so
    /// each edge sits within one step of the timeline's guess.
    private func refined(_ gap: (constellation: Constellation, interval: DateInterval)) -> (constellation: Constellation, interval: DateInterval) {
        guard let range = scanRange, let timeline = timelines[gap.constellation], !timeline.isEmpty else { return gap }
        let step = range.duration / Double(timeline.count)
        let start = edge(of: gap.constellation, from: gap.interval.start.addingTimeInterval(-step), to: gap.interval.start)
        let end = gap.interval.end >= trip.end ? trip.end
            : edge(of: gap.constellation, from: gap.interval.end.addingTimeInterval(-step), to: gap.interval.end)
        return (gap.constellation, DateInterval(start: start, end: max(start, end)))
    }

    /// The earliest blackout starting after `date` in any constellation, within the trip.
    /// Runs from where signal drops to where it comes back (or the end of the scan).
    private func nextGap(after date: Date) -> (constellation: Constellation, interval: DateInterval)? {
        constellations.compactMap { constellation -> (constellation: Constellation, interval: DateInterval)? in
            guard let timeline = timelines[constellation] else { return nil }
            let from = (index(of: date, in: timeline) ?? -1) + 1
            guard from < timeline.count else { return nil }
            // A gap starts where covered flips to not covered...
            guard let i = (from..<timeline.count).first(where: { !timeline[$0] && ($0 == 0 || timeline[$0 - 1]) }) else { return nil }
            // ...and ends at the next covered step.
            let start = self.date(of: i, in: timeline)
            let end = timeline[i...].firstIndex(of: true).map { self.date(of: $0, in: timeline) } ?? trip.end
            return (constellation, DateInterval(start: start, end: max(start, end)))
        }
        .filter { $0.interval.start <= trip.end }
        .min { $0.interval.start < $1.interval.start }
    }

    /// e.g. "Globalstar drops out 3× (longest 12 min, 25 min total) · Iridium never drops out"
    private var gapsSummary: String {
        constellations.compactMap { constellation -> String? in
            guard let timeline = timelines[constellation], let range = scanRange, !timeline.isEmpty else { return nil }
            let stepMinutes = range.duration / Double(timeline.count) / 60
            var gaps: [Int] = []
            var run = 0
            for covered in timeline + [true] {
                if covered { if run > 0 { gaps.append(run) }; run = 0 } else { run += 1 }
            }
            guard let longest = gaps.max() else { return "\(constellation.name) never drops out" }
            let total = Int((Double(gaps.reduce(0, +)) * stepMinutes).rounded())
            let totalText = total >= 60 ? "\(total / 60)h \(total % 60)m" : "\(total) min"
            return "\(constellation.name) drops out \(gaps.count)× (longest \(Int((Double(longest) * stepMinutes).rounded())) min, \(totalText) total)"
        }
        .joined(separator: " · ")
    }
}
