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
    let windows: [VisibilityWindow]

    var body: some View {
        TimelineView(.animation) { context in
            let status = passStatus(windows, at: context.date)
            let highlighted = followed ?? status.current?.satName ?? status.next?.satName
            
            Canvas { ctx, _ in
                for ts in satellites {
                    guard let p = groundPoint(tracked: ts, at: context.date),
                          let pt = proxy.convert(CLLocationCoordinate2D(latitude: p.lat, longitude: p.lon), to: .local)
                    else { continue }
                    let isHighlighted = ts.tle.name == highlighted
                    let r: CGFloat = 4
                    let dot = Path(ellipseIn: CGRect(x: pt.x - r, y: pt.y - r, width: r * 2, height: r * 2))

                    if isHighlighted {
                        let hr: CGFloat = 12   // halo radius
                        let halo = Path(ellipseIn: CGRect(x: pt.x - hr, y: pt.y - hr, width: hr * 2, height: hr * 2))
                        ctx.fill(halo, with: .color(.gray.opacity(0.4)))
                    }
                    
                    ctx.fill(dot, with: .color(ts.constellation.color))
                }
            }
        }
        .allowsHitTesting(false)
    }
}
