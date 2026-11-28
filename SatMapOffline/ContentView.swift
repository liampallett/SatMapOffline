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
    @State private var layer: MapLayer = .satellites
    
    @State private var searchQuery: String = ""
    @FocusState private var searchFocused: Bool
    
    @State private var trackedSatellites: [TrackedSatellite] = []
    
    @State private var coverage: [Constellation:Double] = [:]
    @State private var windows: [VisibilityWindow] = []
    
    @State private var followed: String?
    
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
                SatelliteOverlay(proxy: proxy, satellites: visibleSatellites, followed: followed, windows: windows)
            }
            .safeAreaInset(edge: .bottom) {
                VStack(alignment: .leading, spacing: 12) {
                    if !coverage.isEmpty {
                        CoverageCard(coverage: coverage, windows: windows) { name in
                            followed = name
                        }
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
        .task(id: followed) {
            guard let name = followed,
                  let sat = trackedSatellites.first(where: { $0.tle.name == name })
            else { return }

            let distance: Double = 8_000_000   // metres. Enough to see a footprint, tweak to taste

            // 1. Fly out to the satellite
            if let p = groundPoint(tracked: sat, at: Date().addingTimeInterval(1.5)) {
                withAnimation(.easeInOut(duration: 1.5)) {
                    position = .camera(MapCamera(centerCoordinate: CLLocationCoordinate2D(latitude: p.lat, longitude: p.lon), distance: distance))
                }
            }
            try? await Task.sleep(for: .seconds(1.5))

            // 2. Track it
            while !Task.isCancelled {
                if position.positionedByUser {
                    followed = nil
                    break
                }
                if let p = groundPoint(tracked: sat, at: Date().addingTimeInterval(0.15)) {
                    withAnimation(.linear(duration: 0.15)) {
                        position = .camera(MapCamera(centerCoordinate: CLLocationCoordinate2D(latitude: p.lat, longitude: p.lon), distance: distance))
                    }
                }
                try? await Task.sleep(for: .seconds(0.15))
            }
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
}

#Preview {
    ContentView()
}
