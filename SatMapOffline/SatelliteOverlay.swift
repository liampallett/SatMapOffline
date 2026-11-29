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
    /// Live coverage: shade every satellite's footprint.
    let showCoverage: Bool
    /// How far ahead of the real clock to show the sky (0 = live).
    let timeOffset: TimeInterval

    var body: some View {
        TimelineView(.animation) { context in
            let now = context.date.addingTimeInterval(timeOffset)
            let highlighted = followed

            Canvas { ctx, size in
                // MapKit's convert() returns nil for points off screen (most of a 2,000+ km
                // footprint when zoomed in) and wraps longitudes (tearing footprints over the
                // poles), so on the flat map we project lat/lon to the screen ourselves.
                // Only when MapKit is showing a globe do we fall back to convert() plus a
                // "big jump" check that stops shapes smearing across the wrap.
                let projection = MercatorProjection(proxy: proxy, size: size)
                let maxJump: CGFloat? = projection == nil ? size.width / 2 : nil
                let toScreen: (Double, Double) -> CGPoint? = { lat, lon in
                    if let projection { return projection.point(lat: lat, lon: lon) }
                    return proxy.convert(CLLocationCoordinate2D(latitude: lat, longitude: lon), to: .local)
                }

                // Coverage first (bottom layer). All of a constellation's footprints go into
                // ONE path, filled once: overlaps don't stack darker, so the shading just means
                // "covered right now" and bare map means "not covered".
                if showCoverage {
                    for constellation in Constellation.allCases {
                        // Paint every footprint fully opaque into a separate layer, then lay
                        // that whole layer over the map at 25%. Overlaps can't stack darker or
                        // cancel each other out (the dark "holes" from filling one combined
                        // path), so the tint just means "covered".
                        var tinted = ctx
                        tinted.opacity = 0.25
                        tinted.drawLayer { layer in
                            for ts in satellites where ts.constellation == constellation {
                                // 24 edge points instead of 64: plenty for a filled area, and
                                // it keeps ~90 footprints a frame cheap.
                                guard let p = groundPoint(tracked: ts, at: now),
                                      let area = footprintPath(lat: p.lat, lon: p.lon, alt: p.alt, steps: 24,
                                                               maxJump: maxJump, projection: projection)
                                else { continue }
                                layer.fill(area, with: .color(constellation.color))
                            }
                        }
                    }
                }

                // Paths next, so dots draw on top of them.
                for ts in satellites {
                    guard let track = tracks[ts.tle.name] else { continue }
                    let isFollowed = ts.tle.name == highlighted
                    var line = Path()
                    var previous: (coord: CLLocationCoordinate2D, pt: CGPoint)?
                    for coord in track {
                        guard let pt = toScreen(coord.latitude, coord.longitude) else { previous = nil; continue }
                        // New segment instead of a line across the whole map when the path
                        // crosses the 180° line, or neighbouring points land on different
                        // copies of a wrapped, zoomed-out world.
                        if let previous,
                           abs(coord.longitude - previous.coord.longitude) < 180,
                           abs(pt.x - previous.pt.x) < (maxJump ?? .infinity) {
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
                    guard let p = groundPoint(tracked: ts, at: now) else { continue }
                    let isHighlighted = ts.tle.name == highlighted

                    // Followed satellite: shade the patch of ground it can reach. Drawn even
                    // when the satellite itself is off screen, since its footprint may not be.
                    if isHighlighted,
                       let area = footprintPath(lat: p.lat, lon: p.lon, alt: p.alt, steps: 64,
                                                maxJump: maxJump, projection: projection) {
                        ctx.fill(area, with: .color(.gray.opacity(0.3)))
                    }

                    guard let pt = toScreen(p.lat, p.lon) else { continue }
                    let r: CGFloat = 4
                    let dot = Path(ellipseIn: CGRect(x: pt.x - r, y: pt.y - r, width: r * 2, height: r * 2))
                    ctx.fill(dot, with: .color(ts.constellation.color))
                }
            }
        }
        .allowsHitTesting(false)
    }

    /// A footprint as a screen shape, or nil if it can't be drawn cleanly (it would smear
    /// across a wrapped, zoomed-out world).
    private func footprintPath(lat: Double, lon: Double, alt: Double, steps: Int,
                               maxJump: CGFloat?, projection: MercatorProjection?) -> Path? {
        let edges = footprint(lat: lat, lon: lon, altitude: alt, steps: steps)
        guard !edges.isEmpty else { return nil }

        // Globe view: MapKit's own convert(), refusing shapes that smear across the
        // wrapped world.
        guard let projection else {
            var area = Path()
            var previous: CGPoint?
            for edge in edges {
                guard let pt = proxy.convert(CLLocationCoordinate2D(latitude: edge.lat, longitude: edge.lon), to: .local)
                else { continue }
                if let previous, let maxJump, abs(pt.x - previous.x) > maxJump { return nil }
                if previous == nil { area.move(to: pt) } else { area.addLine(to: pt) }
                previous = pt
            }
            guard previous != nil else { return nil }
            area.closeSubpath()
            return area
        }

        // Our projection. Make the edge longitudes continuous (no 360° jumps between
        // neighbours), then shift the WHOLE shape onto the visible copy of the world.
        // Wrapping each point separately tore shapes near the 180° line into streaks.
        var lons = edges.map(\.lon)
        for i in 1..<lons.count {
            while lons[i] - lons[i - 1] > 180 { lons[i] -= 360 }
            while lons[i] - lons[i - 1] < -180 { lons[i] += 360 }
        }
        let shift = projection.wrapShift(for: lon)

        var area = Path()
        for (i, edge) in edges.enumerated() {
            let pt = projection.point(lat: edge.lat, lon: lons[i] + shift, wrap: false)
            if i == 0 { area.move(to: pt) } else { area.addLine(to: pt) }
        }

        // A footprint that contains a pole goes all the way round the world, so its edge
        // never closes on itself on a flat map: close it over the pole instead.
        let radiusDegrees = footprintAngle(altitude: alt) * 180 / .pi
        if abs(lat) + radiusDegrees >= 90, let first = lons.first, let last = lons.last {
            let poleLat: Double = lat > 0 ? 85 : -85
            area.addLine(to: projection.point(lat: poleLat, lon: last + shift, wrap: false))
            area.addLine(to: projection.point(lat: poleLat, lon: first + shift, wrap: false))
        }

        area.closeSubpath()
        return area
    }
}

/// Our own lat/lon → screen mapping for the flat (Web Mercator) map. Unlike
/// MapProxy.convert, it works for points off screen and for longitudes past ±180°, so
/// footprints (including ones over a pole) draw as whole shapes at any zoom.
///
/// Built from the screen centre and the map's scale, not the screen corners: corners are
/// ambiguous once the view is very wide, which is why this used to give up past 90° across
/// and polar coverage vanished. Returns nil if the map isn't flat Mercator (zoomed out far
/// enough that MapKit shows a globe), checked by comparing against MapKit at a test point.
/// Needs a north-up, unpitched map (rotation and pitch are turned off on the Map).
struct MercatorProjection {
    private let centreLon: Double
    private let centreY: Double
    /// Longitude degrees per screen point. Mercator's vertical scale is the same, in radians.
    private let degreesPerPoint: Double
    private let size: CGSize

    init?(proxy: MapProxy, size: CGSize) {
        let mid = CGPoint(x: size.width / 2, y: size.height / 2)
        guard let centre = proxy.convert(mid, from: .local),
              let right = proxy.convert(CGPoint(x: mid.x + 100, y: mid.y), from: .local)
        else { return nil }
        var dLon = right.longitude - centre.longitude
        if dLon < 0 { dLon += 360 }                          // stepped over the 180° line
        guard dLon > 0 else { return nil }

        centreLon = centre.longitude
        centreY = Self.mercatorY(centre.latitude)
        degreesPerPoint = dLon / 100
        self.size = size

        // Flat-map check: where MapKit puts a point near the left edge should match us.
        let testScreen = CGPoint(x: 10, y: size.height * 0.4)
        guard let test = proxy.convert(testScreen, from: .local) else { return nil }
        let ours = point(lat: test.latitude, lon: test.longitude)
        guard hypot(ours.x - testScreen.x, ours.y - testScreen.y) < 8 else { return nil }
    }

    /// The multiple of 360° to add to a longitude so it lands within 180° of the view's centre.
    func wrapShift(for lon: Double) -> Double {
        ((centreLon - lon) / 360).rounded() * 360
    }

    /// Screen position of a lat/lon. With `wrap`, the longitude is first moved onto the
    /// visible copy of the world; pass false when the caller has already shifted a shape.
    ///   x = centre.x + (λ − λ₀) / scale
    ///   y = centre.y − (y(φ) − y(φ₀)) / (scale · π/180)
    func point(lat: Double, lon: Double, wrap: Bool = true) -> CGPoint {
        let l = wrap ? lon + wrapShift(for: lon) : lon
        let x = size.width / 2 + (l - centreLon) / degreesPerPoint
        let y = size.height / 2 - (Self.mercatorY(lat) - centreY) / (degreesPerPoint * .pi / 180)
        return CGPoint(x: x, y: y)
    }

    /// Mercator's vertical coordinate: y = ln(tan(π/4 + φ/2)), clamped near the poles.
    private static func mercatorY(_ lat: Double) -> Double {
        let phi = min(max(lat, -85), 85) * .pi / 180
        return log(tan(.pi / 4 + phi / 2))
    }
}
