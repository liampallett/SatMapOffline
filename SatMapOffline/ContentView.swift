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

enum MapLayer: String, CaseIterable, Identifiable {
    case none = "Map only", satellites = "Satellites", paths = "Satellites + paths", heatmap = "Coverage heatmap"
    var id: Self { self }
}

struct ContentView: View {
    @State private var locationManager = CLLocationManager()
    @State private var position: MapCameraPosition = .automatic
    @State private var pin: CLLocationCoordinate2D?
    @State private var layer: MapLayer = .satellites
    
    @State private var searchQuery: String = ""
    @FocusState private var searchFocused: Bool
    
    @State private var trackedSatellites: [TrackedSatellite] = []
    
    @State private var coverage: [Constellation:Double] = [:]
    @State private var windows: [VisibilityWindow] = []
    
    var body: some View {
        // Read here, at the top of body, so SwiftUI rebuilds the view (and the Canvas
        // gets fresh data) whenever the satellites load or the layer changes.
        let visibleSatellites = layer == .none ? [] : trackedSatellites
        
        MapReader { proxy in
            Map(position: $position) {
                if let pin {
                    Marker("Camp", coordinate: pin)
                }
            }
            .onTapGesture { tapPoint in
                pin = proxy.convert(tapPoint, from: .local)
            }
            .overlay {
                // Drawn ourselves rather than as map annotations: MapKit can't re-place
                // annotations every frame smoothly, but a Canvas redraw is cheap.
                TimelineView(.animation) { context in
                    Canvas { ctx, _ in
                        for ts in visibleSatellites {
                            guard let p = groundPoint(tracked: ts, at: context.date) else { continue }
                            guard let pt = proxy.convert(CLLocationCoordinate2D(latitude: p.lat, longitude: p.lon), to: .local) else { continue }
                            let r: CGFloat = 4
                            let dot = Path(ellipseIn: CGRect(x: pt.x - r, y: pt.y - r, width: r * 2, height: r * 2))
                            ctx.fill(dot, with: .color(ts.constellation.color))
                            ctx.stroke(dot, with: .color(.white), lineWidth: 1)
                        }
                    }
                }
                .allowsHitTesting(false)
            }
            .safeAreaInset(edge: .bottom) {
                VStack(alignment: .leading, spacing: 12) {
                    if !coverage.isEmpty {
                        VStack(alignment: .leading, spacing: 4) {
                            HStack {
                                ForEach(Constellation.allCases, id: \.self) { constellation in
                                    if let value = coverage[constellation] {
                                        Text("\(constellation.name) \(value.formatted(.percent.precision(.fractionLength(0))))")
                                            .foregroundStyle(constellation.color)
                                    }
                                }
                            }
                            
                            TimelineView(.periodic(from: .now, by: 30)) { context in
                                let state = status(at: context.date)
                                if let current = state.current {
                                    let end = current.end.formatted(date: .omitted, time: .shortened)
                                    Text("Overhead now: \(current.satName) until \(end)")
                                        .font(.subheadline)
                                        .foregroundStyle(.secondary)
                                } else if let next = state.next {
                                    let start = next.start.formatted(date: .omitted, time: .shortened)
                                    let minutes = Int(next.end.timeIntervalSince(next.start) / 60)
                                    let elevation = Int(next.maxElevation)
                                    Text("Next pass: \(next.satName) at \(start) · \(minutes) min · peak \(elevation)°")
                                        .font(.subheadline)
                                        .foregroundStyle(.secondary)
                                } else {
                                    Text("No passes left in this window. Drop the pin again to rescan.")
                                        .font(.subheadline)
                                        .foregroundStyle(.secondary)
                                }
                            }
                        }
                        .padding(.horizontal, 8)
                        .padding(.top, 4)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    
                    HStack(spacing: 8) {
                        Button {
                            Task { await locateUser() }
                        } label: {
                            circleIcon("location.fill")
                        }
                        
                        HStack {
                            TextField("Search a place", text: $searchQuery)
                                .textFieldStyle(.plain)
                                .submitLabel(.search)
                                .focused($searchFocused)
                                .onSubmit { Task { await searchPlace() } }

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
                            Picker("Layers", selection: $layer) {
                                ForEach(MapLayer.allCases.filter { $0 != .heatmap }) { Text($0.rawValue).tag($0) }
                            }
                        } label: {
                            circleIcon("square.2.layers.3d")
                        }
                    }
                }
                .padding(12)
                .glassEffect(.regular, in: RoundedRectangle(cornerRadius: 32))
                .padding(.horizontal)
            }
            .mapStyle(.standard(elevation: .realistic))
        }
        .task {
            var all: [TrackedSatellite] = []
            var stale: [Constellation] = []
            
            let maxAge: TimeInterval = 2 * 60 * 60
            
            for constellation in Constellation.allCases {
                // 1. Show whatever's cached straight away, however old.
                let cached = cachedTLEs(group: constellation.celestrakGroup)
                if let cached { all += track(cached.tles, as: constellation) }
                
                // 2. If there's no cache or it's stale, refresh in the background.
                //    If that fails (e.g. no signal), we just keep showing the cache.
                let isStale = cached.map { $0.age > maxAge } ?? true
                if isStale {
                    stale.append(constellation)
                }
            }
            trackedSatellites = all
            
            for constellation in stale {
                do {
                    let fresh = track(try await refreshTLEs(group: constellation.celestrakGroup), as: constellation)
                    trackedSatellites = trackedSatellites.filter{ $0.constellation != constellation } + fresh
                } catch { print("TLE refresh failed, keeping cached data:", error) }
            }
        }
        .task(id: pin.map { [$0.latitude, $0.longitude] }) {
            if let pin { runScan(at: pin) }
        }
    }
    
    
    private func locateUser() async {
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
        let request = MKLocalSearch.Request()
        request.naturalLanguageQuery = searchQuery
        
        do {
            let response = try await MKLocalSearch(request: request).start()
            guard let item = response.mapItems.first else { return }
            let coord = item.location.coordinate
            pin = coord
            position = .region(MKCoordinateRegion(center: coord, span: MKCoordinateSpan(latitudeDelta: 0.5, longitudeDelta: 0.5)))
            searchFocused = false
        } catch { print("Search failed:", error) }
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
        var allWindows: [VisibilityWindow] = []
        
        for constellation in Constellation.allCases {
            let result = visibilityWindows(
                trackedSats: trackedSatellites.filter { $0.constellation == constellation },
                lat: pin.latitude,
                lon: pin.longitude,
                from: Date(),
                to: Date().addingTimeInterval(12 * 3600)
            )
            
            coverage[constellation] = result.coverage
            allWindows += result.windows
        }
        
        windows = allWindows.sorted { $0.start < $1.start }
    }
    
    private func status(at now: Date) -> (current: VisibilityWindow?, next: VisibilityWindow?) {
        let current = windows
            .filter { $0.start <= now && $0.end > now }
            .max { $0.end < $1.end }
        let next = current == nil ? windows.first { $0.start > now } : nil
        return (current, next)
    }
}

#Preview {
    ContentView()
}
