# SatMapOffline

<img src="SatMapOffline/Assets.xcassets/AppIcon.appiconset/AppIcon.png" width="120" align="right" alt="SatMapOffline icon">

Know exactly when you'll have satellite signal before you lose phone signal. Drop a pin on your campsite and SatMapOffline predicts when the satellites behind iPhone Emergency SOS (Globalstar), Garmin inReach (Iridium) and Starlink Direct to Cell will be overhead, entirely offline.

Built solo in 24 hours at **HackSheffield11** for the theme **"Off the Grid"**.

---

# What the Project Is

**What it does.** SatMapOffline shows every Globalstar, Iridium and Starlink Direct to Cell satellite moving live on a map, along with the patch of ground each one can currently reach. Drop a pin and it tells you whether you're covered right now, when the next pass is, and how much of the next 12 hours you'll have signal. Plan a trip and it scans the whole trip, shows a timeline of when each network drops out, lets you play the trip back on the map, and sends you a notification five minutes before each blackout.

**Who it's for.** Hikers, campers, sailors and anyone heading somewhere without phone signal who's relying on satellite messaging as their safety net.

**The problem.** Phones and Garmins can now text via satellite, but those satellites aren't always overhead. Low-orbit constellations have gaps, and nothing tells you when they'll happen. The worst time to find out is when you need help. SatMapOffline answers "when will I be able to reach someone?" before you leave, and keeps answering once you're out of signal.

**What makes it different.**
- **Fully offline.** Orbits are cached on the device and propagated with SGP4, so predictions keep working with no signal at all. Notifications are local, so they fire off-grid too.
- **Per network.** Your iPhone, a friend's Garmin and a T-Mobile phone each go dark at different times. You see all three side by side.
- **Honest about its data.** Predictions drift as orbit data ages, so the app warns you once its cache is more than three days old and refreshes everything when you plan a trip.

---

# How It Works

1. **Orbit data.** TLEs (two-line element sets) are fetched from [CelesTrak](https://celestrak.org) and cached on disk. On launch the cache is shown straight away, however old, and refreshed in the background if it's more than 2 hours old.
2. **Propagation.** Each TLE is turned into an SGP4 model once ([SatelliteKit](https://github.com/gavineadie/SatelliteKit)). Positions come out in the TEME frame and are rotated into Earth-fixed coordinates using Greenwich Mean Sidereal Time, then converted to latitude, longitude and altitude.
3. **Visibility.** For a ground point, the satellite's position is converted into local look angles (azimuth and elevation, via the SEZ frame). A satellite counts as usable above 10° elevation.
4. **Footprints.** The ground a satellite can serve is a circle of angular radius δ = arccos(R·cos ε / (R + h)) − ε, where R is Earth's radius, h the altitude and ε the 10° minimum elevation. It's traced with the great-circle destination formula so it keeps the right shape on a Mercator map, including footprints that wrap over the poles.
5. **Scans.** Coverage for a pin is a time-stepped scan: at each step, is any satellite in that constellation above 10°? That gives coverage percentages, pass windows and a per-step timeline. Gaps in the timeline become the trip's blackouts and notifications. The exact moment of the shown time is checked live and gap edges are refined by bisection, so the text always matches what's drawn on the map.
6. **Rendering.** Satellites and footprints are drawn on a SwiftUI `Canvas` over MapKit at display refresh rate, using our own Mercator projection.

---

# Engineering Decisions

**Canvas overlay instead of MapKit annotations.**
- *Alternatives:* `Annotation`/`Marker` per satellite, `MapPolygon` footprints.
- *Why:* Repositioning 100+ annotations every frame stuttered badly and used around 78% CPU. A `TimelineView(.animation)` + `Canvas` redraw is cheap and smooth.
- *Trade-off:* Taps have to be hit-tested by hand, and the map must stay north-up and unpitched (rotation and pitch are disabled).

**Our own Mercator projection.**
- *Alternatives:* `MapProxy.convert` for every point.
- *Why:* `convert` returns nil for points off screen (most of a 2,500 km footprint when zoomed in to a campsite) and wraps longitudes, which tore footprints apart over the poles. The projection is rebuilt each frame from the screen centre and the map's scale, and checked against MapKit at one point.
- *Trade-off:* When MapKit switches to the 3D globe at extreme zoom-out, it falls back to `convert` and polar footprints can drop out.

**Cache-first TLE loading.**
- *Why:* The app's whole point is working without signal, so it must never block on the network. Stale data is shown immediately and replaced when fresh data arrives.
- *Trade-off:* Old data gets less accurate, so the app warns past three days and refreshes when a trip is planned.

**Coarse trip scan + live checks.**
- *Alternatives:* Scanning every 60 s for the whole trip.
- *Why:* A week-long trip at 60 s steps across ~750 satellites is millions of propagations on the main thread. The scan uses at most ~1,440 steps, and the shown moment is checked exactly, with gap edges found by bisection.
- *Trade-off:* The timeline strip can miss gaps shorter than one step on long trips. There's a slight freeze when moving the pin.

**Starlink: Direct to Cell only.**
- *Why:* Only DTC satellites talk to ordinary phones, and pulling all ~10,000 Starlinks would be pointless and heavy. CelesTrak's `NAME=DTC` query picks out the ~650 tagged satellites.

**Spherical Earth.**
- *Why:* Simpler maths, and the error (a few km) is tiny next to a 2,000+ km footprint. SGP4 output was checked against N2YO: positions agreed within 0.3° and a predicted 7° pass matched.

---

# Tech Stack

- **Languages:** Swift
- **Frameworks/libraries:** SwiftUI, MapKit, CoreLocation, UserNotifications, [SatelliteKit](https://github.com/gavineadie/SatelliteKit) (SGP4/SDP4)
- **Tools and platforms:** Xcode, iOS 26 (Liquid Glass UI), CelesTrak GP data

---

# What I Learned

- Orbital mechanics in practice: TLEs, SGP4, the TEME → Earth-fixed → geodetic chain, sidereal time and look angles, and checking all of it against a real tracker.
- Map projections properly: why Mercator breaks near the poles, why footprints aren't circles on a flat map, and how much of a framework's "convert" you can actually trust.
- SwiftUI performance: when to stop fighting the framework (annotations) and draw it yourself, and how state has to be read for a `Canvas` to redraw.
- MapKit camera animations can't be interrupted, which shaped how follow mode works.
- Scoping a solo 24-hour build: features got cut (heatmap, sky plot) when a simpler version answered the question better.

---

# How to Run the Project

- **Prerequisites:** a Mac with Xcode 26+, an iPhone on iOS 26.6+ (or the simulator), an Apple developer account for signing.
- **Installation:**
  ```bash
  git clone https://github.com/liampallett/SatMapOffline.git
  open SatMapOffline/SatMapOffline.xcodeproj
  ```
  Xcode fetches SatelliteKit through Swift Package Manager.
- **Running:** select your team under Signing & Capabilities, choose your iPhone, press Run. Launch it once with internet so it can cache orbit data. After that it works offline.
- **Try it:** tap the map to drop a pin, open the layers menu to switch constellations, tap a satellite to follow it, then tap the calendar to plan a trip and press play.

---

# Project Structure

```
SatMapOffline/
├── SatMapOfflineApp.swift   App entry, notification delegate
├── ContentView.swift        Map, bottom bar, follow mode, scans, data loading
├── SatelliteOverlay.swift   Canvas drawing: dots, footprints, paths; Mercator projection
├── CoverageCard.swift       Coverage %, next pass, followed satellite details
├── PassLine.swift           "Overhead now / Next pass" line
├── Trip.swift               Trip model and planning sheet
├── TripCard.swift           Trip timeline strip, scrubber, playback, blackout replay
├── Notifications.swift      Gap extraction and local notifications
├── Orbit.swift              Propagation, frames, look angles, footprints, visibility scans
├── TLE.swift                CelesTrak fetch, parsing, on-disk cache
├── Constellation.swift      Globalstar / Iridium / Starlink DTC: names, queries, colours
├── MapLayer.swift           Map layer options
└── Assets.xcassets          App icon (default, dark, tinted)
docs/
├── planned.md               Roadmap
├── schedule.md              Hackathon schedule
└── icon*.svg                Icon sources
```

---

# Future Improvements

- **Home screen widget and Live Activity:** "No Globalstar until 14:36" at a glance and as a lock-screen countdown during a trip.
- **Globe view:** satellites floating at altitude around a spinnable 3D Earth (RealityKit).
- **AR pointing view:** hold your phone up to see where in the sky to aim.
- **Terrain and obstructions:** valleys and tree cover block low satellites; a horizon mask from elevation data would make predictions far more realistic.
- **Ground stations:** Globalstar is a bent-pipe system, so it also needs a ground station in view. Coverage currently assumes geometry only.
- **Performance:** move scans off the main thread so long trips can use finer steps without freezing.

---

Licensed under the [MIT License](LICENSE.md).
