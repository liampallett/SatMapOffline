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
                    Text("\(String(format: "%.4f", pin.latitude)), \(String(format: "%.4f", pin.longitude))")
                        .padding()
                        .background(.ultraThinMaterial, in: Capsule())
                        .padding(.bottom, 40)
                }
            }
        }
        .task {
            do {
                let globalstar = try await fetchTLEGroup(group: "globalstar")
                let tles = parseTLEs(globalstar)
                print(tles.count, tles.first?.name ?? "none")
            } catch {
                print("Error: ", error)
            }
        }
    }
}

#Preview {
    ContentView()
}
