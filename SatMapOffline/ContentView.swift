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
    @State private var satPositions: [String: CLLocationCoordinate2D] = [:]
    
    @State private var coverage: Double?
    @State private var windows: [VisibilityWindow] = []
    
    var body: some View {
        MapReader { proxy in
            Map(position: $position) {
                if let pin {
                    Marker("Camp", coordinate: pin)
                }
                
                if layer != .none {
                    ForEach(trackedSatellites, id: \.tle.name) { ts in
                        if let coord = satPositions[ts.tle.name] {
                            Annotation(ts.tle.name, coordinate: coord) {
                                Circle()
                                    .fill(.yellow)
                                    .frame(width: 8, height: 8)
                            }
                            .annotationTitles(.hidden)
                        }
                    }
                }
            }
            .onTapGesture { tapPoint in
                pin = proxy.convert(tapPoint, from: .local)
            }
            .safeAreaInset(edge: .bottom) {
                VStack(alignment: .leading, spacing: 12) {
                    if let coverage {
                        VStack(alignment: .leading, spacing: 4) {
                            let coverageText = coverage.formatted(.percent.precision(.fractionLength(0)))
                            Text("Globalstar coverage (next 12hrs): \(coverageText)")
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
            while !Task.isCancelled {
                let now = Date()
                var sats: [String: CLLocationCoordinate2D] = [:]
                for ts in trackedSatellites {
                    if let p = groundPoint(tracked: ts, at: now) {
                        sats[ts.tle.name] = (CLLocationCoordinate2D(latitude: p.lat, longitude: p.lon))
                    }
                }
                satPositions = sats
                try? await Task.sleep(for: .milliseconds(8))
            }
        }
        .task {
            do {
                let tles = try await loadTLEs(group: "globalstar", maxAge: 2 * 60 * 60)
                trackedSatellites = tles.compactMap { tle -> TrackedSatellite? in
                    guard let elements = try? Elements(tle.name, tle.line1, tle.line2) else { return nil }
                    
                    return TrackedSatellite(
                        tle: tle,
                        satellite: Satellite(elements: elements),
                        epoch: epochDate(from: tle.line1)
                        
                    )
                }
            }
            catch {
                print("TLE load failed:", error)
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
        let result = visibilityWindows(
            trackedSats: trackedSatellites,
            lat: pin.latitude,
            lon: pin.longitude,
            from: Date(),
            to: Date().addingTimeInterval(12 * 3600)
        )
        coverage = result.coverage
        windows = result.windows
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
