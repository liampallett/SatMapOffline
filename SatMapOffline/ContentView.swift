//
//  ContentView.swift
//  SatMapOffline
//
//  Created by Liam Pallett on 2026-11-28.
//

import MapKit
import SwiftUI

struct ContentView: View {
    @State private var position: MapCameraPosition = .automatic
    @State private var pin: CLLocationCoordinate2D?
    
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
            .overlay(alignment: .bottom) {
                if let pin {
                    Text("Lat: \(String(format: "%.4f", pin.latitude)), Lon: \(String(format: "%.4f", pin.longitude))")
                        .padding()
                        .background(.ultraThinMaterial, in: Capsule())
                        .padding(.bottom, 40)
                }
            }
        }
        .task {
            do {
                let tles = try await loadTLEs(group: "globalstar", maxAge: 2 * 60 * 60)
                print(tles.count, tles.first?.name ?? "none")
                
                let now = Date()
                let position = try propagate(tles[0], at: now)
                let ecef = temeToECEF(position, gmst: gmst(at: now))
                let latLonAlt = ecefToLatLonAlt(ecef)
                print(latLonAlt)
            } catch {
                print("Error: ", error)
            }
        }
    }
}

#Preview {
    ContentView()
}
