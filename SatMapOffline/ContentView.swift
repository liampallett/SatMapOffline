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
        .task {
            do {
                let tles = try await loadTLEs(group: "globalstar", maxAge: 2 * 60 * 60)
                print(tles.count, tles.first?.name ?? "none")
                
                let now = Date()
                let satPosition = try propagate(tles[0], at: now)
                let ecef = temeToECEF(satPosition, gmst: gmst(at: now))
                let latLonAlt = ecefToLatLonAlt(ecef)
                print(latLonAlt)
                
                var cal = Calendar(identifier: .gregorian)
                cal.timeZone = TimeZone(identifier: "UTC")!
                let t = cal.date(from: DateComponents(year: 2026, month: 11, day: 29, hour: 5, minute: 8))!

                let sat = temeToECEF(try propagate(tles[0], at: t), gmst: gmst(at: t))
                let obs = observerECEF(lat: 53.3815, lon: -1.4817)
                print(lookAngles(satECEF: sat, observerECEF: obs, lat: 53.3815, lon: -1.4817))
                
                let result = visibilityWindows(tles: tles, lat: 53.3815, lon: -1.4817,
                                               from: Date(), to: Date().addingTimeInterval(12 * 3600))
                print("Coverage:", result.coverage)
                for w in result.windows.prefix(5) { print(w.satName, w.start, w.end, w.maxElevation) }
            } catch {
                print("Error: ", error)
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
            .frame(width: 50, height: 50)
            .contentShape(Circle())
            .background(.ultraThinMaterial, in: Circle())
    }
}

#Preview {
    ContentView()
}
