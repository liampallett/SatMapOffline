//
//  SatelliteOverlay.swift
//  SatMapOffline
//

import MapKit
import SwiftUI

/// Draws satellites on top of the map, redrawn every display frame.
///
/// Drawn ourselves rather than as map annotations: MapKit can't re-place
/// annotations every frame smoothly, but a Canvas redraw is cheap.
struct SatelliteOverlay: View {
    let proxy: MapProxy
    let satellites: [TrackedSatellite]
    let followed: String?

    var body: some View {
        TimelineView(.animation) { context in
            let highlighted = followed
            
            Canvas { ctx, _ in
                for ts in satellites {
                    guard let p = groundPoint(tracked: ts, at: context.date),
                          let pt = proxy.convert(CLLocationCoordinate2D(latitude: p.lat, longitude: p.lon), to: .local)
                    else { continue }
                    let isHighlighted = ts.tle.name == highlighted
                    let r: CGFloat = 4
                    let dot = Path(ellipseIn: CGRect(x: pt.x - r, y: pt.y - r, width: r * 2, height: r * 2))

                    // Followed satellite: shade the patch of ground it can reach.
                    if isHighlighted {
                        var area = Path()
                        for edge in footprint(lat: p.lat, lon: p.lon, altitude: p.alt) {
                            guard let edgePt = proxy.convert(CLLocationCoordinate2D(latitude: edge.lat, longitude: edge.lon), to: .local)
                            else { continue }
                            if area.isEmpty { area.move(to: edgePt) } else { area.addLine(to: edgePt) }
                        }
                        area.closeSubpath()
                        ctx.fill(area, with: .color(.gray.opacity(0.3)))
                    }
                    
                    ctx.fill(dot, with: .color(ts.constellation.color))
                }
            }
        }
        .allowsHitTesting(false)
    }
}
