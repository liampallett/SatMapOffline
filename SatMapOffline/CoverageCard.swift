//
//  CoverageCard.swift
//  SatMapOffline
//

import CoreLocation
import SwiftUI

/// The bottom card, in up to two sections:
/// - pin dropped: "Next 12 hours", per-constellation coverage, and the overhead/next pass
/// - following a satellite: that satellite's live details (plus how it relates to the pin, if any)
struct CoverageCard: View {
    let coverage: [Constellation: Double]
    let windows: [VisibilityWindow]
    let satellites: [TrackedSatellite]
    let pin: CLLocationCoordinate2D?
    let followed: String?
    /// How far ahead of the real clock the card describes (0 = live).
    let timeOffset: TimeInterval
    /// Label for the coverage line, e.g. "Next 12h" or "Trip".
    let title: String
    let onFollow: (String) -> Void
    let onStop: () -> Void
    /// False in trip mode, where the trip card shows coverage instead.
    let showsCoverage: Bool
    let onClearPin: () -> Void

    var body: some View {
        let followedSat = followed.flatMap { name in satellites.first { $0.tle.name == name } }
        let showCoverage = showsCoverage && pin != nil && !coverage.isEmpty

        VStack(alignment: .leading, spacing: 10) {
            if showCoverage {
                coverageSection(showPassLine: followedSat == nil)
            }
            if showCoverage && followedSat != nil {
                Divider()
            }
            if let followedSat {
                satelliteSection(followedSat)
            }
        }
        .padding(.horizontal, 8)
        .padding(.top, 4)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    // MARK: Pin coverage

    /// The pass line is hidden while following: the satellite section covers it.
    private func coverageSection(showPassLine: Bool) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 10) {
                Text(title).foregroundStyle(.secondary)
                ForEach(Constellation.allCases, id: \.self) { constellation in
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

            if showPassLine {
                // Re-picks every 30s so the line updates as satellites rise and set.
                TimelineView(.periodic(from: .now, by: 30)) { context in
                    let now = context.date.addingTimeInterval(timeOffset)
                let state = passStatus(windows, at: now)
                    Group {
                        if let window = state.current ?? state.next {
                            Button { onFollow(window.satName) } label: {
                                PassLine(window: window, now: now, isLive: timeOffset == 0)
                            }
                        } else {
                            Text("No passes left in this window. Drop the pin again to rescan.")
                        }
                    }
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .buttonStyle(.plain)
                }
            }
        }
    }

    // MARK: Followed satellite

    private func satelliteSection(_ sat: TrackedSatellite) -> some View {
        // Updates every second: position, altitude and sky position change continuously.
        TimelineView(.periodic(from: .now, by: 1)) { context in
            let now = context.date.addingTimeInterval(timeOffset)
            VStack(alignment: .leading, spacing: 4) {
                HStack {
                    Circle()
                        .fill(sat.constellation.color)
                        .frame(width: 8, height: 8)
                    Text(sat.tle.name).bold()
                    Text(sat.constellation.name).foregroundStyle(.secondary)
                    Spacer()
                    Button { onStop() } label: {
                        Image(systemName: "xmark")
                            .foregroundStyle(.white)
                    }
                }

                Group {
                    if let ground = groundPoint(tracked: sat, at: now) {
                        Text("\(formatLatLon(ground.lat, ground.lon)) · \(Int(ground.alt)) km up")
                    }

                    // One line relative to the pin: where to look now, and when it's usable.
                    if let pin, let sky = skyPosition(of: sat, fromLat: pin.latitude, lon: pin.longitude, at: now) {
                        let pass = windows.first { $0.satName == sat.tle.name && $0.end > now }
                        let direction = compassDirection(sky.azimuth)
                        if sky.elevation >= 10, let pass {
                            Text("In range · \(Int(sky.elevation))° \(direction) · until \(pass.end.formatted(date: .omitted, time: .shortened))")
                        } else if let pass {
                            Text("Out of range · next pass \(pass.start.formatted(date: .omitted, time: .shortened)), peak \(Int(pass.maxElevation))°")
                        } else {
                            Text("Out of range · no passes in the next 12h")
                        }
                    }
                }
                .font(.subheadline)
                .foregroundStyle(.secondary)
            }
        }
    }

    /// e.g. 53.4, -1.5 → "53.4°N, 1.5°W"
    private func formatLatLon(_ lat: Double, _ lon: Double) -> String {
        let ns = lat >= 0 ? "N" : "S"
        let ew = lon >= 0 ? "E" : "W"
        return String(format: "%.1f°%@, %.1f°%@", abs(lat), ns, abs(lon), ew)
    }
}
