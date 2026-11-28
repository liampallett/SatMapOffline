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
    /// Live coverage: faintly shade every satellite's footprint.
    let showCoverage: Bool
    /// How far ahead of the real clock to show the sky (0 = live).
    let timeOffset: TimeInterval

    var body: some View {
        TimelineView(.animation) { context in
            let now = context.date.addingTimeInterval(timeOffset)
            let highlighted = followed
            
            Canvas { ctx, size in
                // Coverage first (bottom layer). All of a constellation's footprints go into
                // ONE path, filled once: overlaps don't stack darker, so the shading just means
                // "covered right now" and bare map means "not covered".
                if showCoverage {
                    for constellation in Constellation.allCases {
                        var covered = Path()
                        for ts in satellites where ts.constellation == constellation {
                            // 24 edge points instead of 64: plenty for a filled area, and it
                            // keeps ~90 footprints a frame cheap.
                            guard let p = groundPoint(tracked: ts, at: now),
                                  let area = footprintPath(lat: p.lat, lon: p.lon, alt: p.alt, steps: 24, width: size.width)
                            else { continue }
                            covered.addPath(area)
                        }
                        ctx.fill(covered, with: .color(constellation.color.opacity(0.25)))
                    }
                }

                // Paths next, so dots draw on top of them.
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
                    guard let p = groundPoint(tracked: ts, at: now),
                          let pt = proxy.convert(CLLocationCoordinate2D(latitude: p.lat, longitude: p.lon), to: .local)
                    else { continue }
                    let isHighlighted = ts.tle.name == highlighted
                    let r: CGFloat = 4
                    let dot = Path(ellipseIn: CGRect(x: pt.x - r, y: pt.y - r, width: r * 2, height: r * 2))

                    // Followed satellite: shade the patch of ground it can reach.
                    if isHighlighted, let area = footprintPath(lat: p.lat, lon: p.lon, alt: p.alt, steps: 64, width: size.width) {
                        ctx.fill(area, with: .color(.gray.opacity(0.3)))
                    }
                    
                    ctx.fill(dot, with: .color(ts.constellation.color))
                }
            }
        }
        .allowsHitTesting(false)
    }

    /// A footprint as a screen shape, or nil if it can't be drawn cleanly: when it
    /// crosses the 180° line or the zoomed-out map wraps, neighbouring edge points land
    /// far apart on screen and the fill would smear across the whole map.
    private func footprintPath(lat: Double, lon: Double, alt: Double, steps: Int, width: CGFloat) -> Path? {
        var area = Path()
        var previous: CGPoint?
        for edge in footprint(lat: lat, lon: lon, altitude: alt, steps: steps) {
            guard let pt = proxy.convert(CLLocationCoordinate2D(latitude: edge.lat, longitude: edge.lon), to: .local)
            else { continue }
            if let previous, abs(pt.x - previous.x) > width / 2 { return nil }
            if previous == nil { area.move(to: pt) } else { area.addLine(to: pt) }
            previous = pt
        }
        guard previous != nil else { return nil }
        area.closeSubpath()
        return area
    }
}
