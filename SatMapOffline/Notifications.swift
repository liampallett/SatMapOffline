//
//  Notifications.swift
//  SatMapOffline
//

import Foundation
import UserNotifications

/// Shows notifications as banners even while the app is open (iOS hides them by default).
final class NotificationDelegate: NSObject, UNUserNotificationCenterDelegate {
    nonisolated func userNotificationCenter(_ center: UNUserNotificationCenter,
                                willPresent notification: UNNotification) async -> UNNotificationPresentationOptions {
        [.banner, .sound]
    }
}

/// The stretches of a coverage timeline with no signal, as dates.
/// Step i covers range.start + i·step, where step = range.duration / timeline.count.
/// A gap starts where covered flips to not covered and ends at the next covered step
/// (or the end of the range). Accurate to one step.
func gaps(in timeline: [Bool], range: DateInterval) -> [DateInterval] {
    guard !timeline.isEmpty else { return [] }
    let step = range.duration / Double(timeline.count)
    var result: [DateInterval] = []
    var gapStart: Int?
    for i in 0...timeline.count {
        let covered = i == timeline.count || timeline[i]
        if !covered, gapStart == nil { gapStart = i }
        if covered, let start = gapStart {
            let from = range.start.addingTimeInterval(Double(start) * step)
            let to = i == timeline.count ? range.end : range.start.addingTimeInterval(Double(i) * step)
            result.append(DateInterval(start: from, end: to))
            gapStart = nil
        }
    }
    return result
}

/// Replace any scheduled notifications with a heads-up 5 minutes before each upcoming
/// no-signal gap on the trip. Local notifications, so they fire with no signal at all.
func scheduleGapNotifications(timelines: [Constellation: [Bool]], range: DateInterval,
                              constellations: [Constellation]) async {
    let center = UNUserNotificationCenter.current()
    // Only prompts the first time; afterwards just returns the answer.
    guard (try? await center.requestAuthorization(options: [.alert, .sound])) == true else { return }
    center.removeAllPendingNotificationRequests()

    let now = Date()
    let warning: TimeInterval = 5 * 60
    let time = Date.FormatStyle(date: .omitted, time: .shortened)

    var requests: [(fire: Date, request: UNNotificationRequest)] = []
    for constellation in constellations {
        guard let timeline = timelines[constellation] else { continue }
        for gap in gaps(in: timeline, range: range) where gap.start > now {
            let fire = max(gap.start.addingTimeInterval(-warning), now.addingTimeInterval(2))
            let minutes = Int((gap.duration / 60).rounded())

            let content = UNMutableNotificationContent()
            content.title = gap.start.timeIntervalSince(fire) >= warning - 1
                ? "\(constellation.name) drops out in 5 min"
                : "\(constellation.name) drops out at \(gap.start.formatted(time))"
            content.body = gap.end >= range.end
                ? "No \(constellation.name) from \(gap.start.formatted(time)) for the rest of the trip."
                : "No \(constellation.name) from \(gap.start.formatted(time)) until \(gap.end.formatted(time)) (\(minutes) min)."
            content.sound = .default

            let comps = Calendar.current.dateComponents([.year, .month, .day, .hour, .minute, .second], from: fire)
            let trigger = UNCalendarNotificationTrigger(dateMatching: comps, repeats: false)
            let id = "gap-\(constellation.name)-\(Int(gap.start.timeIntervalSince1970))"
            requests.append((fire, UNNotificationRequest(identifier: id, content: content, trigger: trigger)))
        }
    }

    // iOS keeps at most 64 pending notifications per app: schedule the soonest 60.
    for item in requests.sorted(by: { $0.fire < $1.fire }).prefix(60) {
        try? await center.add(item.request)
    }
}

/// Cancel every scheduled gap notification (the trip ended).
func cancelGapNotifications() {
    UNUserNotificationCenter.current().removeAllPendingNotificationRequests()
}
