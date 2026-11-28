//
//  Orbit.swift
//  SatMapOffline
//
//  Created by Liam Pallett on 2026-11-28.
//

import Foundation
import SatelliteKit

struct TrackedSatellite {
    let tle: TLE
    let satellite: Satellite
    let constellation: Constellation
    let epoch: Date
}

/// Parse each TLE into a ready-to-propagate satellite, skipping any that fail.
func track(_ tles: [TLE], as constellation: Constellation) -> [TrackedSatellite] {
    tles.compactMap { tle -> TrackedSatellite? in
        guard let elements = try? Elements(tle.name, tle.line1, tle.line2) else { return nil }
        return TrackedSatellite(
            tle: tle,
            satellite: Satellite(elements: elements),
            constellation: constellation,
            epoch: epochDate(from: tle.line1)
        )
    }
}

struct VisibilityWindow {
    let satName: String
    let start: Date
    let end: Date
    let maxElevation: Double
}

func epochDate(from line1: String) -> Date {
    let epoch = line1.dropFirst(18).prefix(14)
    
    let year = 2000 + Int(epoch.prefix(2))!
    let day = (Double(epoch.dropFirst(2))! - 1)
    
    var cal = Calendar(identifier: .gregorian)
    cal.timeZone = TimeZone(identifier: "UTC")!
    let jan1 = cal.date(from: DateComponents(year: year, month: 1, day: 1))!
    let date = jan1.addingTimeInterval(day * 86400)
    
    return date
}

func propagate(_ trackedSat: TrackedSatellite, at date: Date) throws -> SIMD3<Double> {
    let mins = date.timeIntervalSince(trackedSat.epoch) / 60
    let p = try trackedSat.satellite.position(minsAfterEpoch: mins)
    return SIMD3<Double>(p.x, p.y, p.z)
}

func gmst(at date: Date) -> Double {
    let jd = date.timeIntervalSince1970 / 86400 + 2440587.5 // Unix epoch
    let daysSinceJ2000 = jd - 2451545.0
    let gmstDeg = 280.46061837 + 360.98564736629 * daysSinceJ2000
    let gmstDegWrapped = gmstDeg.truncatingRemainder(dividingBy: 360) + (gmstDeg < 0 ? 360 : 0)
    let gmstRad = gmstDegWrapped * .pi / 180
    return gmstRad
}

func temeToECEF(_ r: SIMD3<Double>, gmst theta: Double) -> SIMD3<Double> {
    let cosTheta = cos(theta)
    let sinTheta = sin(theta)
    
    let xE = cosTheta * r.x + sinTheta * r.y
    let yE = -sinTheta * r.x + cosTheta * r.y
    let zE = r.z
    
    return SIMD3<Double>(xE, yE, zE)
}

func ecefToLatLonAlt(_ r: SIMD3<Double>) -> (lat: Double, lon: Double, alt: Double) {
    let lat = atan2(r.z, sqrt(r.x * r.x + r.y * r.y)) * (180 / .pi)
    let lon = atan2(r.y, r.x) * (180 / .pi)
    let alt = (r * r).sum().squareRoot() - 6371.0
    
    return (lat: lat, lon: lon, alt: alt)
}

func observerECEF(lat: Double, lon: Double) -> SIMD3<Double> {
    let phi = lat * .pi / 180
    let lambda = lon * .pi / 180
    
    let earthRadius = 6371.0
    
    let x = earthRadius * cos(phi) * cos(lambda)
    let y = earthRadius * cos(phi) * sin(lambda)
    let z = earthRadius * sin(phi)
    
    return SIMD3<Double>(x, y, z)
}

func lookAngles(satECEF: SIMD3<Double>, observerECEF: SIMD3<Double>, lat: Double, lon: Double) -> (azimuth: Double, elevation: Double) {
    let rho = satECEF - observerECEF
    let phi = lat * .pi / 180
    let lambda = lon * .pi / 180
    
    let south = sin(phi) * cos(lambda) * rho.x + sin(phi) * sin(lambda) * rho.y - cos(phi) * rho.z
    let east = -sin(lambda) * rho.x + cos(lambda) * rho.y
    let zenith = cos(phi) * cos(lambda) * rho.x + cos(phi) * sin(lambda) * rho.y + sin(phi) * rho.z
    
    let range = (rho * rho).sum().squareRoot()
    var azimuth = atan2(east, -south)
    var elevation = asin(zenith / range)
    
    azimuth = (azimuth * 180 / .pi)
    if azimuth < 0 {
        azimuth = azimuth + 360
    }
    elevation = elevation  * 180 / .pi
    
    return (azimuth: azimuth, elevation: elevation)
}

func visibilityWindows(trackedSats: [TrackedSatellite], lat: Double, lon: Double, from: Date, to: Date, step: TimeInterval = 60, minElevation: Double = 10) -> (windows: [VisibilityWindow], coverage: Double, timeline: [Bool]) {
    var windows: [VisibilityWindow] = []
    let observer = observerECEF(lat: lat, lon: lon)
    let timeSteps = Array(stride(from: from, to: to, by: step))
    var covered = Array(repeating: false, count: timeSteps.count)
    
    for trackedSat in trackedSats {
        var windowStart: Date? = nil
        var peak = 0.0
        
        for (i, t) in timeSteps.enumerated() {
            guard let position = try? propagate(trackedSat, at: t) else {
                continue
            }
            let satECEF = temeToECEF(position, gmst: gmst(at: t))
            let angles = lookAngles(satECEF: satECEF, observerECEF: observer, lat: lat, lon: lon)
            
            if angles.elevation >= minElevation {
                covered[i] = true
                if windowStart == nil {
                    windowStart = t
                }
                peak = max(peak, angles.elevation)
            } else if windowStart != nil {
                windows.append(VisibilityWindow(satName: trackedSat.tle.name, start: windowStart!, end: t, maxElevation: peak))
                windowStart = nil
                peak = 0
            }
        }
        
        if windowStart != nil {
            windows.append(VisibilityWindow(satName: trackedSat.tle.name, start: windowStart!, end: to, maxElevation: peak))
        }
    }
    
    let coverage = Double(covered.filter { $0 }.count) / Double(covered.count)
    // `covered` is the timeline: one entry per step, true if any satellite was usable.
    return (windows: windows.sorted { $0.start < $1.start }, coverage: coverage, timeline: covered)
}

/// True if any of these satellites is at least `minElevation` above the horizon at this
/// moment. The exact check for one instant, matching the footprints drawn on the map.
func isCovered(by trackedSats: [TrackedSatellite], lat: Double, lon: Double, at date: Date, minElevation: Double = 10) -> Bool {
    let observer = observerECEF(lat: lat, lon: lon)
    let g = gmst(at: date)
    return trackedSats.contains { trackedSat in
        guard let position = try? propagate(trackedSat, at: date) else { return false }
        let angles = lookAngles(satECEF: temeToECEF(position, gmst: g), observerECEF: observer, lat: lat, lon: lon)
        return angles.elevation >= minElevation
    }
}

func groundPoint(tracked: TrackedSatellite, at date: Date) -> (lat: Double, lon: Double, alt: Double)? {
    guard let pos = try? propagate(tracked, at: date) else {
        return nil
    }
    let ecef = temeToECEF(pos, gmst: gmst(at: date))
    return ecefToLatLonAlt(ecef)
}

/// Where a satellite sits in the sky, seen from a point on the ground (degrees).
func skyPosition(of tracked: TrackedSatellite, fromLat lat: Double, lon: Double, at date: Date) -> (azimuth: Double, elevation: Double)? {
    guard let pos = try? propagate(tracked, at: date) else { return nil }
    let satECEF = temeToECEF(pos, gmst: gmst(at: date))
    return lookAngles(satECEF: satECEF, observerECEF: observerECEF(lat: lat, lon: lon), lat: lat, lon: lon)
}

/// 0–360° azimuth to an 8-point compass direction, e.g. 118° → "SE".
func compassDirection(_ azimuth: Double) -> String {
    let points = ["N", "NE", "E", "SE", "S", "SW", "W", "NW"]
    return points[Int((azimuth + 22.5) / 45) % 8]
}

/// What to show right now: the visible satellite that stays up longest, otherwise the next pass.
/// Assumes `windows` is sorted by start time.
func passStatus(_ windows: [VisibilityWindow], at now: Date) -> (current: VisibilityWindow?, next: VisibilityWindow?) {
    let current = windows
        .filter { $0.start <= now && $0.end > now }
        .max { $0.end < $1.end }
    let next = current == nil ? windows.first { $0.start > now } : nil
    return (current, next)
}

/// How far a satellite can "see", as the angle at Earth's centre (radians) between the
/// point directly below it and the edge of its footprint.
///
/// δ = arccos( R·cos ε / (R + h) ) − ε
/// R = Earth radius (km), h = altitude (km), ε = minimum usable elevation angle.
/// ~0.46 rad (~26°, ~2,900 km radius) for Globalstar at ~1,414 km with ε = 10°.
func footprintAngle(altitude h: Double, minElevation: Double = 10) -> Double {
    let R = 6371.0
    let eps = minElevation * .pi / 180
    return acos(R * cos(eps) / (R + h)) - eps
}

/// The outline of a satellite's coverage footprint on the ground (degrees).
///
/// Walks round the edge: for each bearing θ, the point an angular distance δ away from
/// the sub-satellite point (φ₁, λ₁) on a sphere is
///   φ₂ = asin( sin φ₁·cos δ + cos φ₁·sin δ·cos θ )
///   λ₂ = λ₁ + atan2( sin θ·sin δ·cos φ₁, cos δ − sin φ₁·sin φ₂ )
/// Drawing these points (rather than a circle) keeps the shape correct on a flat
/// Mercator map, where footprints stretch towards the poles.
func footprint(lat: Double, lon: Double, altitude: Double, minElevation: Double = 10, steps: Int = 64) -> [(lat: Double, lon: Double)] {
    let delta = footprintAngle(altitude: altitude, minElevation: minElevation)
    let phi1 = lat * .pi / 180
    let lambda1 = lon * .pi / 180

    return (0..<steps).map { i in
        let theta = Double(i) / Double(steps) * 2 * .pi
        let phi2 = asin(sin(phi1) * cos(delta) + cos(phi1) * sin(delta) * cos(theta))
        let lambda2 = lambda1 + atan2(sin(theta) * sin(delta) * cos(phi1),
                                      cos(delta) - sin(phi1) * sin(phi2))
        return (lat: phi2 * 180 / .pi, lon: lambda2 * 180 / .pi)
    }
}

/// Points on the ground beneath a satellite between two times, for drawing its path.
func groundTrack(of tracked: TrackedSatellite, from start: Date, to end: Date, step: TimeInterval) -> [(lat: Double, lon: Double)] {
    stride(from: start, through: end, by: step).compactMap { t in
        groundPoint(tracked: tracked, at: t).map { (lat: $0.lat, lon: $0.lon) }
    }
}

