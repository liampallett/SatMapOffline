//
//  CoverageCard.swift
//  SatMapOffline
//

import SwiftUI

/// Per-constellation coverage for the next 12h, plus a live "overhead now / next pass" line.
struct CoverageCard: View {
    let coverage: [Constellation: Double]
    let windows: [VisibilityWindow]
    let onFollow: (String) -> Void   // takes a satellite name, returns nothing
    
    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                ForEach(Constellation.allCases, id: \.self) { constellation in
                    if let value = coverage[constellation] {
                        Text("\(constellation.name) \(value.formatted(.percent.precision(.fractionLength(0))))")
                            .foregroundStyle(constellation.color)
                    }
                }
            }

            // Re-picks every 30s so the line updates as satellites rise and set.
            TimelineView(.periodic(from: .now, by: 30)) { context in
                Group {
                    let state = passStatus(windows, at: context.date)
                    if let current = state.current {
                        let end = current.end.formatted(date: .omitted, time: .shortened)
                        Button { onFollow(current.satName) } label: {
                            Text("Overhead now: \(current.satName) until \(end)")
                        }
                    } else if let next = state.next {
                        let start = next.start.formatted(date: .omitted, time: .shortened)
                        let minutes = Int(next.end.timeIntervalSince(next.start) / 60)
                        let elevation = Int(next.maxElevation)
                        Button { onFollow(next.satName) } label: {
                            Text("Next pass: \(next.satName) at \(start) · \(minutes) min · peak \(elevation)°")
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
        .padding(.horizontal, 8)
        .padding(.top, 4)
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}
