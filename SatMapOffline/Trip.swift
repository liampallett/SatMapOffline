//
//  Trip.swift
//  SatMapOffline
//

import SwiftUI

/// A planned trip: when it starts and how long it lasts. The pin is the campsite.
struct Trip: Equatable {
    var start: Date
    var duration: TimeInterval
    var end: Date { start.addingTimeInterval(duration) }
}

/// Sheet for creating or editing a trip: start date/time + duration, showing when it ends.
struct TripSheet: View {
    let existing: Trip?
    let hasPin: Bool
    /// When the oldest cached satellite data was downloaded.
    let dataUpdated: Date?
    let onSave: (Trip) -> Void
    let onEnd: () -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var start: Date
    @State private var days: Int
    @State private var hours: Int

    init(existing: Trip?, hasPin: Bool, dataUpdated: Date?, onSave: @escaping (Trip) -> Void, onEnd: @escaping () -> Void) {
        self.existing = existing
        self.hasPin = hasPin
        self.dataUpdated = dataUpdated
        self.onSave = onSave
        self.onEnd = onEnd
        // Editing: start from the existing trip. New: next whole hour, for 2 days.
        let nextHour = Calendar.current.nextDate(after: .now, matching: DateComponents(minute: 0), matchingPolicy: .nextTime) ?? .now
        let duration = existing?.duration ?? 2 * 86_400
        _start = State(initialValue: existing?.start ?? nextHour)
        _days = State(initialValue: Int(duration) / 86_400)
        _hours = State(initialValue: (Int(duration) % 86_400) / 3_600)
    }

    private var duration: TimeInterval { TimeInterval(days * 86_400 + hours * 3_600) }
    private var end: Date { start.addingTimeInterval(duration) }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    DatePicker("Start", selection: $start, displayedComponents: [.date, .hourAndMinute])
                    Stepper("\(days) \(days == 1 ? "day" : "days")", value: $days, in: 0...14)
                    Stepper("\(hours) \(hours == 1 ? "hour" : "hours")", value: $hours, in: 0...23)
                } footer: {
                    if duration > 0 {
                        Text("Ends \(end.formatted(.dateTime.weekday(.abbreviated).day().month(.abbreviated).hour().minute()))")
                    } else {
                        Text("Set a duration.")
                    }
                }

                if !hasPin {
                    Section {
                        Label("No pin dropped, so the trip will use your current location.", systemImage: "location")
                            .font(.subheadline)
                    }
                }

                // Prepare for trip: planning refreshes every constellation's orbits, so
                // predictions stay accurate once you're out of signal.
                Section {
                    Label {
                        Text(dataUpdated.map { "Satellite data updated \($0.formatted(.relative(presentation: .named)))" }
                             ?? "No satellite data downloaded yet")
                    } icon: {
                        Image(systemName: "arrow.down.circle")
                    }
                    .font(.subheadline)
                } footer: {
                    Text("\(existing == nil ? "Planning" : "Saving") downloads the latest orbits, so predictions stay accurate once you're out of signal. Do it before you leave.")
                }

                if existing != nil {
                    Section {
                        Button("End trip", role: .destructive) {
                            onEnd()
                            dismiss()
                        }
                    }
                }
            }
            .navigationTitle(existing == nil ? "Plan a trip" : "Edit trip")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(existing == nil ? "Plan" : "Save") {
                        onSave(Trip(start: start, duration: duration))
                        dismiss()
                    }
                    .disabled(duration <= 0)
                }
            }
        }
    }
}
