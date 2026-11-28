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

    var body: some View {
        TimelineView(.animation) { context in
            Canvas { ctx, _ in
                for ts in satellites {
                    guard let p = groundPoint(tracked: ts, at: context.date),
                          let pt = proxy.convert(CLLocationCoordinate2D(latitude: p.lat, longitude: p.lon), to: .local)
                    else { continue }
                    let r: CGFloat = 4
                    let dot = Path(ellipseIn: CGRect(x: pt.x - r, y: pt.y - r, width: r * 2, height: r * 2))
                    ctx.fill(dot, with: .color(ts.constellation.color))
                    ctx.stroke(dot, with: .color(.white), lineWidth: 1)
                }
            }
        }
        .allowsHitTesting(false)
    }
}
