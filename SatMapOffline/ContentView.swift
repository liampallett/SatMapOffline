//
//  ContentView.swift
//  SatMapOffline
//
//  Created by Liam Pallett on 2026-11-28.
//

import CoreLocation
import MapKit
import SwiftUI

struct ContentView: View {
    @State private var locationManager = CLLocationManager()
    @State private var position: MapCameraPosition = .automatic
    @State private var pin: CLLocationCoordinate2D?
    
    @State private var searchQuery: String = ""
    @FocusState private var searchFocused: Bool
    
    @State private var tles: [TLE] = []
    @State private var coverage: Double?
    @State private var nextWindow: VisibilityWindow?
    
    var body: some View {
        MapReader { proxy in
            Map(position: $position) {
                if let pin {
                    Marker("Camp", coordinate: pin)
                }
            }
            .onTapGesture { tapPoint in
                pin = proxy.convert(tapPoint, from: .local)
            }
            .safeAreaInset(edge: .bottom) {
                VStack(alignment: .leading, spacing: 4) {
                    if let coverage {
                        VStack(alignment: .leading, spacing: 4) {
                            let coverageText = coverage.formatted(.percent.precision(.fractionLength(0)))
                            Text("Globalstar coverage (next 12hrs): \(coverageText)")
                            if let nextWindow {
                                let name = nextWindow.satName
                                let start = nextWindow.start.formatted(date: .omitted, time: .shortened)
                                let end = nextWindow.end.formatted(date: .omitted, time: .shortened)
                                let minutes = Int(nextWindow.end.timeIntervalSince(nextWindow.start) / 60)
                                let elevation = Int(nextWindow.maxElevation)
                                if nextWindow.start <= Date() {
                                    Text("Overhead now: \(name) until \(end)")
                                        .font(.subheadline)
                                        .foregroundStyle(.secondary)
                                } else {
                                    Text("Next pass: \(name) at \(start): \(minutes), peak \(elevation) km")
                                        .font(.subheadline)
                                        .foregroundStyle(.secondary)
                                }
                            }
                        }
                        .padding()
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 20))
                    }
                    
                    HStack(spacing: 8) {
                        Button {
                            Task { await locateUser() }
                        } label: {
                            circleIcon("location.fill")
                        }
                        
                        TextField("Search a place", text: $searchQuery)
                            .textFieldStyle(.plain)
                            .submitLabel(.search)
                            .focused($searchFocused)
                            .onSubmit { Task { await searchPlace() } }
                            .padding(.horizontal, 20)
                            .frame(height: 50)
                            .contentShape(Capsule())
                            .onTapGesture { searchFocused = true }
                            .background(.ultraThinMaterial, in: Capsule())
                        
                        Button {
                            Task { await searchPlace() }
                        } label: {
                            circleIcon("magnifyingglass")
                        }
                    }
                    .padding(.horizontal)
                }
            }
        }
        .task {
            do { tles = try await loadTLEs(group: "globalstar", maxAge: 2 * 60 * 60) }
            catch { print("TLE load failed:", error) }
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
            .frame(width: 50, height: 50)
            .contentShape(Circle())
            .background(.ultraThinMaterial, in: Circle())
    }
    
    private func runScan(at pin: CLLocationCoordinate2D) {
        guard !tles.isEmpty else { return }
        let result = visibilityWindows(tles: tles, lat: pin.latitude, lon: pin.longitude, from: Date(), to: Date().addingTimeInterval(12 * 3600))
        coverage = result.coverage
        nextWindow = result.windows.first { $0.end > Date() }
        
        print(coverage ?? -1)
    }
}

#Preview {
    ContentView()
}
