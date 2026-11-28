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
    let tracks: [String: [CLLocationCoordinate2D]]

    var body: some View {
        TimelineView(.animation) { context in
            let highlighted = followed
            
            Canvas { ctx, size in
                // Paths first, so dots draw on top of them.
                for ts in satellites {
                    guard let track = tracks[ts.tle.name] else { continue }
                    let isFollowed = ts.tle.name == highlighted
                    var line = Path()
                    var previous: (coord: CLLocationCoordinate2D, pt: CGPoint)?
                    for coord in track {
                        guard let pt = proxy.convert(coord, to: .local) else { previous = nil; continue }
                        // Start a new segment instead of drawing a line across the whole map when
                        // the path crosses the 180° line, or when the zoomed-out map wraps and
                        // neighbouring points land on different copies of the world.
                        if let previous,
                           abs(coord.longitude - previous.coord.longitude) < 180,
                           abs(pt.x - previous.pt.x) < size.width / 2 {
                            line.addLine(to: pt)
                        } else {
                            line.move(to: pt)
                        }
                        previous = (coord, pt)
                    }
                    ctx.stroke(line,
                               with: .color(ts.constellation.color.opacity(isFollowed ? 0.9 : 0.35)),
                               lineWidth: isFollowed ? 2 : 1)
                }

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
