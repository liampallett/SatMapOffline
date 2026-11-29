//
//  ContentView.swift
//  SatMapOffline
//
//  Created by Liam Pallett on 2026-11-28.
//

import CoreLocation
import MapKit
import SatelliteKit
import SwiftUI

struct ContentView: View {
    @State private var locationManager = CLLocationManager()
    @State private var position: MapCameraPosition = .automatic
    @State private var pin: CLLocationCoordinate2D?
    @State private var layer: MapLayer = .coverage   // coverage over the pin is the point of the app
    
    @State private var searchQuery: String = ""
    @FocusState private var searchFocused: Bool
    /// Shown in the search pill when a search finds nothing or can't run (no signal).
    /// Cleared as soon as the query changes.
    @State private var searchMessage: String?
    
    @State private var trackedSatellites: [TrackedSatellite] = []
    
    @State private var coverage: [Constellation:Double] = [:]
    @State private var windows: [VisibilityWindow] = []
    
    @State private var followed: String?
    /// Ground tracks by satellite name. Recomputed every second, not every frame:
    /// once a second is plenty live, and keeps up with trip playback.
    @State private var tracks: [String: [CLLocationCoordinate2D]] = [:]
    /// Constellations switched on in the layers menu. Applies to every layer and the card.
    @State private var enabledConstellations = Set(Constellation.allCases)
    /// How far ahead of the real clock everything shows (0 = live). The time slider sets this.
    @State private var timeOffset: TimeInterval = 0

    /// The planned trip, if any. While set, the scan covers the trip instead of the next 12h.
    @State private var trip: Trip?
    @State private var showTripSheet = false
    /// Per-step "covered?" for each constellation across the scanned range, plus that range.
    /// Drives the trip timeline strip and the no-signal gaps.
    @State private var timelines: [Constellation: [Bool]] = [:]
    @State private var scanRange: DateInterval?

    /// When each constellation's TLEs were last downloaded. Predictions drift as TLEs age.
    @State private var tlesUpdated: [Constellation: Date] = [:]
    @State private var showFreshness = false
    /// Past this age the stale-data warning appears. LEO predictions drift by kilometres
    /// a day, so after a few days pass times can be off by a minute or more.
    private let staleWarningAge: TimeInterval = 3 * 24 * 60 * 60
    
    var body: some View {
        // Read here, at the top of body, so SwiftUI rebuilds the view (and the Canvas
        // gets fresh data) whenever the satellites load or the layer changes.
        let enabledSatellites = trackedSatellites.filter { enabledConstellations.contains($0.constellation) }
        let visibleSatellites = layer == .none ? [] : enabledSatellites
        let enabledNames = Set(enabledSatellites.map(\.tle.name))
        
        MapReader { proxy in
            // Pan and zoom only: the satellite overlay assumes a north-up, flat map.
            Map(position: $position, interactionModes: [.pan, .zoom]) {
                if let pin {
                    Marker("Camp", coordinate: pin)
                }
            }
            .onTapGesture { tapPoint in
                // Tapping a satellite dot follows it; tapping anywhere else drops the pin.
                if let sat = satellite(near: tapPoint, in: visibleSatellites, proxy: proxy) {
                    startFollowing(sat.tle.name)
                } else {
                    pin = proxy.convert(tapPoint, from: .local)
                }
            }
            .simultaneousGesture(
                DragGesture(minimumDistance: 1)
                    .onChanged { _ in stopFollowing() }
            )
            .overlay {
                SatelliteOverlay(proxy: proxy, satellites: visibleSatellites, followed: followed, tracks: tracks, showCoverage: layer == .coverage, timeOffset: timeOffset)
            }
            // Stale-data warning, top left, only when the oldest TLEs are past the limit.
            .overlay(alignment: .topLeading) {
                if let oldest = tlesUpdated.values.min(), Date().timeIntervalSince(oldest) > staleWarningAge {
                    Button { showFreshness = true } label: {
                        Image(systemName: "exclamationmark.triangle.fill")
                            .font(.title3)
                            .foregroundStyle(.yellow)
                            .frame(width: 50, height: 50)
                            .contentShape(Circle())
                    }
                    .glassEffect(.regular, in: Circle())
                    .padding(.leading, 16)
                    .popover(isPresented: $showFreshness) {
                        VStack(alignment: .leading, spacing: 6) {
                            Text("Satellite data is \(Duration.seconds(Date().timeIntervalSince(oldest)).formatted(.units(allowed: [.weeks, .days, .hours], width: .wide, maximumUnitCount: 1))) old")
                                .font(.headline)
                            Text("Predictions drift as orbit data ages, so pass times and coverage may be off. Connect to the internet and reopen the app to refresh.")
                                .font(.subheadline)
                                .foregroundStyle(.secondary)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        .padding()
                        .frame(width: 280)
                        .presentationCompactAdaptation(.popover)
                    }
                }
            }
            .safeAreaInset(edge: .bottom) {
                VStack(alignment: .leading, spacing: 12) {
                    // Trip mode: the trip card (coverage, timeline, scrubber) replaces the coverage section.
                    if let trip, let pin {
                        TripCard(
                            trip: trip,
                            coverage: coverage.filter { enabledConstellations.contains($0.key) },
                            timelines: timelines.filter { enabledConstellations.contains($0.key) },
                            scanRange: scanRange,
                            constellations: Constellation.allCases.filter { enabledConstellations.contains($0) },
                            satellites: enabledSatellites,
                            pin: pin,
                            timeOffset: $timeOffset,
                            onClearPin: { clearPin() }
                        )
                    }

                    if (trip == nil && pin != nil) || followed != nil {
                        CoverageCard(
                            coverage: coverage.filter { enabledConstellations.contains($0.key) },
                            windows: windows.filter { enabledNames.contains($0.satName) },
                            satellites: trackedSatellites,
                            pin: pin,
                            followed: followed,
                            timeOffset: timeOffset,
                            title: trip == nil ? "Next 12h" : "Trip",
                            onFollow: { startFollowing($0) },
                            onStop: { stopFollowing() },
                            showsCoverage: trip == nil,
                            onClearPin: { clearPin() }
                        )
                    }
                    
                    HStack(spacing: 8) {
                        Button {
                            Task { await locateUser() }
                        } label: {
                            circleIcon("location.fill")
                        }
                        
                        HStack {
                            TextField("Search", text: $searchQuery)
                                .textFieldStyle(.plain)
                                .submitLabel(.search)
                                .focused($searchFocused)
                                .onSubmit { Task { await searchPlace() } }
                                .onChange(of: searchQuery) { searchMessage = nil }

                            if let searchMessage {
                                Text(searchMessage)
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                                    .lineLimit(1)
                                    .fixedSize()
                            }

                            Button {
                                Task { await searchPlace() }
                            } label: {
                                Image(systemName: "magnifyingglass")
                                    .foregroundStyle(.white)
                            }
                        }
                        .padding(.horizontal, 20)
                        .frame(height: 50)
                        .contentShape(Capsule())
                        .onTapGesture { searchFocused = true }
                        .background(.fill.tertiary, in: Capsule())
                        
                        Menu {
                            Section("Layer") {
                                Picker("Layer", selection: $layer) {
                                    ForEach(MapLayer.allCases.filter { $0 != .heatmap }) { Text($0.rawValue).tag($0) }
                                }
                            }
                            Section("Constellations") {
                                ForEach(Constellation.allCases, id: \.self) { constellation in
                                    Toggle(constellation.name, isOn: constellationBinding(constellation))
                                }
                            }
                        } label: {
                            circleIcon("square.2.layers.3d")
                        }

                        Button {
                            showTripSheet = true
                        } label: {
                            circleIcon(trip == nil ? "calendar.badge.plus" : "calendar")
                        }
                    }
                }
                .padding(12)
                .glassEffect(.regular, in: RoundedRectangle(cornerRadius: 32))
                .padding(.horizontal)
            }
            .mapStyle(.standard(elevation: .realistic))
            // Switching to "Map only" hides the satellites, so stop following too.
            .onChange(of: layer) {
                if layer == .none { stopFollowing() }
            }
            // Hiding the followed satellite's constellation stops following it.
            .onChange(of: enabledConstellations) {
                if let followed,
                   let sat = trackedSatellites.first(where: { $0.tle.name == followed }),
                   !enabledConstellations.contains(sat.constellation) {
                    stopFollowing()
                }
            }
        }
        .sheet(isPresented: $showTripSheet) {
            TripSheet(existing: trip, hasPin: pin != nil, dataUpdated: tlesUpdated.values.min(), onSave: { newTrip in
                trip = newTrip
                layer = .coverage   // trips are about coverage, so show it
                if pin == nil { Task { await locateUser() } }
                // Prepare for the trip: grab the freshest orbits while there's still signal.
                Task { await refreshSatelliteData(for: Constellation.allCases) }
            }, onEnd: {
                trip = nil
                timeOffset = 0
                cancelGapNotifications()
            })
            .presentationDetents([.medium, .large])
        }
        .task {
            var all: [TrackedSatellite] = []
            var stale: [Constellation] = []
            
            let maxAge: TimeInterval = 2 * 60 * 60
            
            for constellation in Constellation.allCases {
                // 1. Show whatever's cached straight away, however old.
                let cached = cachedTLEs(query: constellation.celestrakQuery)
                if let cached {
                    all += track(cached.tles, as: constellation)
                    tlesUpdated[constellation] = Date().addingTimeInterval(-cached.age)
                }
                
                // 2. If there's no cache or it's stale, refresh in the background.
                //    If that fails (e.g. no signal), we just keep showing the cache.
                let isStale = cached.map { $0.age > maxAge } ?? true
                if isStale {
                    stale.append(constellation)
                }
            }
            trackedSatellites = all
            
            await refreshSatelliteData(for: stale)
        }
        .task(id: pin.map { [$0.latitude, $0.longitude] + (trip.map { [$0.start.timeIntervalSince1970, $0.duration] } ?? [timeOffset]) }) {
            if let pin { runScan(at: pin) }
        }
        // Path for the followed satellite only. Recomputed every second, not every frame.
        // Not keyed on timeOffset: during playback that changes 30 times a second, which
        // restarted this task every frame. Refreshing every second keeps up with playback.
        .task(id: "\(layer.rawValue)|\(followed ?? "")|\(trackedSatellites.count)") {
            while !Task.isCancelled {
                var fresh: [String: [CLLocationCoordinate2D]] = [:]
                if layer != .none, let name = followed,
                   let sat = trackedSatellites.first(where: { $0.tle.name == name }) {
                    let now = Date().addingTimeInterval(timeOffset)
                    // 30 min behind to 60 min ahead, a point every 2 min.
                    fresh[name] = groundTrack(of: sat, from: now.addingTimeInterval(-30 * 60),
                                              to: now.addingTimeInterval(60 * 60), step: 120)
                        .map { CLLocationCoordinate2D(latitude: $0.lat, longitude: $0.lon) }
                }
                tracks = fresh
                try? await Task.sleep(for: .seconds(1))
            }
        }
        .task(id: followed) {
            guard let name = followed,
                  let sat = trackedSatellites.first(where: { $0.tle.name == name })
            else { return }

            // How fast the shown clock is running: 1 live, ~900 during trip playback, 60 in a
            // blackout replay. Measured from how far it moved since the last check, so the
            // camera aims at where the satellite will be when each move finishes.
            var lastReal = Date()
            var lastShown = Date().addingTimeInterval(timeOffset)
            func clockRate() -> Double {
                let real = Date(), shown = real.addingTimeInterval(timeOffset)
                let dt = real.timeIntervalSince(lastReal)
                let rate = dt > 0 ? shown.timeIntervalSince(lastShown) / dt : 1
                lastReal = real; lastShown = shown
                return rate
            }

            // Following makes the card grow, which changes the map's safe area. Starting
            // the camera move in the same instant gets it cut short, so let layout settle.
            try? await Task.sleep(for: .milliseconds(100))

            // 1. Fly out to the satellite
            let flyRate = clockRate()
            if let region = footprintRegion(of: sat, at: Date().addingTimeInterval(timeOffset + 1.5 * flyRate)) {
                withAnimation(.easeInOut(duration: 1.5)) {
                    position = .region(region)
                }
            }
            try? await Task.sleep(for: .seconds(1.5))

            // 2. Track it
            while !Task.isCancelled {
                if position.positionedByUser {
                    followed = nil
                    break
                }
                let rate = clockRate()
                if let region = footprintRegion(of: sat, at: Date().addingTimeInterval(timeOffset + 0.15 * rate)) {
                    withAnimation(.linear(duration: 0.15)) {
                        position = .region(region)
                    }
                }
                try? await Task.sleep(for: .seconds(0.15))
            }
        }
    }
    
    
    /// Download fresh TLEs for these constellations, swapping each in as it arrives.
    /// If a download fails (e.g. no signal), that constellation keeps its cached data.
    /// Rescans the pin afterwards so coverage uses the new orbits.
    private func refreshSatelliteData(for constellations: [Constellation]) async {
        guard !constellations.isEmpty else { return }
        for constellation in constellations {
            do {
                let fresh = track(try await refreshTLEs(query: constellation.celestrakQuery), as: constellation)
                trackedSatellites = trackedSatellites.filter { $0.constellation != constellation } + fresh
                tlesUpdated[constellation] = Date()
            } catch { print("TLE refresh failed, keeping cached data:", error) }
        }
        if let pin { runScan(at: pin) }
    }

    /// A map region centred on the satellite that fits its whole footprint, with some padding.
    private func footprintRegion(of sat: TrackedSatellite, at date: Date) -> MKCoordinateRegion? {
        guard let p = groundPoint(tracked: sat, at: date) else { return nil }
        let radiusDegrees = footprintAngle(altitude: p.alt) * 180 / .pi
        let padding = 1.4   // room around the edge, and for the card covering the bottom
        let latSpan = 2 * radiusDegrees * padding
        // On a Mercator map, a degree of longitude covers less ground away from the
        // equator, so the same physical width needs a wider longitude span.
        let lonSpan = min(latSpan / max(cos(p.lat * .pi / 180), 0.1), 360)
        return MKCoordinateRegion(
            center: CLLocationCoordinate2D(latitude: p.lat, longitude: p.lon),
            span: MKCoordinateSpan(latitudeDelta: latSpan, longitudeDelta: lonSpan)
        )
    }

    /// The satellite dot closest to a tap, if one is within fingertip range.
    private func satellite(near tap: CGPoint, in sats: [TrackedSatellite], proxy: MapProxy) -> TrackedSatellite? {
        let now = Date().addingTimeInterval(timeOffset)
        let candidates = sats.compactMap { sat -> (sat: TrackedSatellite, distance: CGFloat)? in
            guard let p = groundPoint(tracked: sat, at: now),
                  let pt = proxy.convert(CLLocationCoordinate2D(latitude: p.lat, longitude: p.lon), to: .local)
            else { return nil }
            return (sat, hypot(pt.x - tap.x, pt.y - tap.y))
        }
        guard let closest = candidates.min(by: { $0.distance < $1.distance }),
              closest.distance <= 22
        else { return nil }
        return closest.sat
    }

    /// A Toggle binding for one constellation: on = in the set, off = removed from it.
    private func constellationBinding(_ constellation: Constellation) -> Binding<Bool> {
        Binding(
            get: { enabledConstellations.contains(constellation) },
            set: { isOn in
                if isOn { enabledConstellations.insert(constellation) }
                else { enabledConstellations.remove(constellation) }
            }
        )
    }

    /// Remove the pin and everything worked out from it.
    private func clearPin() {
        // A trip is planned for the pin, so removing it ends the trip too.
        if trip != nil {
            trip = nil
            timeOffset = 0
            cancelGapNotifications()
        }
        pin = nil
        coverage = [:]
        windows = []
        timelines = [:]
        scanRange = nil
    }

    /// Follow a satellite, switching the satellites layer back on if it was hidden.
    private func startFollowing(_ name: String) {
        if layer == .none { layer = .satellites }
        followed = name
    }

    /// Stop following. (A brief stutter can remain from MapKit's in-flight camera
    /// animation; snapping the camera here instead froze the user's drag.)
    private func stopFollowing() {
        guard followed != nil else { return }
        followed = nil
    }

    private func locateUser() async {
        stopFollowing()   // otherwise the follow loop drags the camera back to the satellite
        locationManager.requestWhenInUseAuthorization()
        do {
            for try await update in CLLocationUpdate.liveUpdates() {
                if let loc = update.location {
                    let coord = loc.coordinate
                    pin = coord
                    position = .region(MKCoordinateRegion(center: coord, span: MKCoordinateSpan(latitudeDelta: 0.5, longitudeDelta: 0.5)))
                    break
                }
            }
        } catch { print("Location failed:", error) }
    }
    
    private func searchPlace() async {
        guard !searchQuery.trimmingCharacters(in: .whitespaces).isEmpty else { return }
        stopFollowing()
        let request = MKLocalSearch.Request()
        request.naturalLanguageQuery = searchQuery
        
        do {
            let response = try await MKLocalSearch(request: request).start()
            guard let item = response.mapItems.first else { searchMessage = "No results"; return }
            let coord = item.location.coordinate
            pin = coord
            position = .region(MKCoordinateRegion(center: coord, span: MKCoordinateSpan(latitudeDelta: 0.5, longitudeDelta: 0.5)))
            searchFocused = false
        } catch let error as MKError where error.code == .placemarkNotFound {
            searchMessage = "No results"
        } catch {
            // Place search goes to Apple's servers, so it can't work off the grid.
            // Dropping a pin by tapping the map still does.
            print("Search failed:", error)
            searchMessage = "Needs signal"
        }
    }
    
    private func circleIcon(_ name: String) -> some View {
        Image(systemName: name)
            .font(.title3)
            .foregroundStyle(.white)
            .frame(width: 50, height: 50)
            .contentShape(Circle())
            .background(.fill.tertiary, in: Circle())
    }
    
    private func runScan(at pin: CLLocationCoordinate2D) {
        guard !trackedSatellites.isEmpty else { return }

        // A trip scans the whole trip; otherwise the next 12h from the shown time.
        // Long trips use coarser steps (at most ~1,440 per scan) so the scan stays quick.
        let from = trip?.start ?? Date().addingTimeInterval(timeOffset)
        let to = trip?.end ?? from.addingTimeInterval(12 * 3600)
        let step = max(60, to.timeIntervalSince(from) / 1_440)

        var allWindows: [VisibilityWindow] = []
        var newTimelines: [Constellation: [Bool]] = [:]
        for constellation in Constellation.allCases {
            let result = visibilityWindows(
                trackedSats: trackedSatellites.filter { $0.constellation == constellation },
                lat: pin.latitude,
                lon: pin.longitude,
                from: from,
                to: to,
                step: step
            )
            coverage[constellation] = result.coverage
            newTimelines[constellation] = result.timeline
            allWindows += result.windows
        }

        windows = allWindows.sorted { $0.start < $1.start }
        timelines = newTimelines
        scanRange = DateInterval(start: from, end: to)

        // On a trip, warn before each upcoming gap for the constellations switched on.
        if trip != nil {
            let enabled = Constellation.allCases.filter { enabledConstellations.contains($0) }
            let range = DateInterval(start: from, end: to)
            Task { await scheduleGapNotifications(timelines: newTimelines, range: range, constellations: enabled) }
        }
    }
}

#Preview {
    ContentView()
}
