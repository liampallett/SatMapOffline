//
//  PassLine.swift
//  SatMapOffline
//

import SwiftUI

/// One line describing a pass: "Overhead now … until 22:14" or "Next pass … 22:31 · 12 min · peak 63°".
/// Shared by both modes of the card so pass info always reads the same way.
struct PassLine: View {
    let window: VisibilityWindow
    let now: Date
    var showName = true
    /// False when showing a future time, so it reads "Overhead" rather than "Overhead now".
    var isLive = true

    var body: some View {
        let name = showName ? "\(window.satName) · " : ""
        if window.start <= now {
            let end = window.end.formatted(date: .omitted, time: .shortened)
            Text("\(isLive ? "Overhead now" : "Overhead"): \(name)until \(end)")
        } else {
            let start = window.start.formatted(date: .omitted, time: .shortened)
            let minutes = Int(window.end.timeIntervalSince(window.start) / 60)
            Text("Next pass: \(name)\(start) · \(minutes) min · peak \(Int(window.maxElevation))°")
        }
    }
}
