//
//  MapLayer.swift
//  SatMapOffline
//

/// What the map draws on top of the base map. Picked from the layers menu.
enum MapLayer: String, CaseIterable, Identifiable {
    case none = "Map only", satellites = "Satellites", paths = "Satellites + paths", heatmap = "Coverage heatmap"
    var id: Self { self }
}
