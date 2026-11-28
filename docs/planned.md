# Planned features

Rough priority order.

**Done:** MVP (look angles, coverage %, live overhead/next-pass card), "Use my location" button, place search.

## 1. Time slider / trip window (MVP)
**Why:** "I'm camping Fri–Sun, when can I get a signal?" is the actual user question.
**How:** `propagate` already takes any `Date`. Add a date range picker / slider, loop over it in steps, collect visibility windows.

## 2. Satellites + ground tracks on the map (in progress)
**Why:** Shows what's overhead right now; strong demo visual.
**How:**
- Layers menu (bottom bar, `Menu` + `Picker`): Map only / Satellites / Satellites + paths / Heatmap (hidden until built).
- Build each `Satellite` once when TLEs load, not per `propagate` call (needed for smooth updates).
- Dots at each sub-satellite point via `TimelineView(.animation(minimumInterval: 1/30))`; raise the rate if it stays smooth.
- Highlight the current/next satellite from `status(at:)`.
- Tap the card's satellite line to follow it (camera tracks it; "stop following" control so dragging isn't fought).
- Footprint circle (`MapCircle`) only for the followed satellite. Radius: λ = arccos(R·cos ε / (R+h)) − ε, ground radius = R·λ.
- Ground track as `MapPolyline` (±50 min). Watch for lines across the 180° meridian; try `.geodesic`, split segments if needed.

## 3. Coverage heatmap with constellation layers
**Why:** Flashy, and shows where each constellation (and overlaps) covers.
**How:** Grid of points over the visible region; per time step, propagate each satellite once, then elevation-check every grid point. Colour cells by % of time covered, one colour per constellation, with layer toggles. Expensive (Starlink ≈ 9,000 sats): do last.

## ~~4. "Use my location" button~~ ✅ Done
**Why:** GPS works with no signal, so it's the most off-grid feature in the app.
**How:** CoreLocation `CLLocationManager`, `NSLocationWhenInUseUsageDescription` in Info.plist, drop the pin at the result.

## 5. Pass notifications
**Why:** Schedule alerts before losing signal; local notifications need no internet.
**How:** `UNUserNotificationCenter` local notifications at the start of upcoming windows.

## 6. Data freshness label
**Why:** SGP4 accuracy degrades as TLEs age; honest about limits.
**How:** Show cache file age in the UI; warn past ~7 days. Fold into notifications ("Last cached: 7 days ago. Open app to fetch new data").

## 7. "Prepare for trip" button
**Why:** Makes the offline cache a visible feature.
**How:** Call `loadTLEs` for every constellation group in one tap, show progress + last-updated time.

## 8. Globe view (distant: only if everything else is done)
**Why:** Showcase view: satellites floating at height around a spinnable Earth. MapKit can't place annotations at altitude, so this needs its own 3D scene.
**How:** Separate RealityKit view, swapped in by a toggle button at the top of the screen; hides the bottom bar entirely (layers/search/pin don't apply). Textured Earth sphere (NASA Blue Marble, public domain, bundled), one small sphere per satellite at ECEF ÷ 6371 (distance needn't be realistic), drag to spin, no zoom-in. Stretch: pin on the surface with lines to currently visible satellites.


## Polish (if time)
- Search: show "No results" instead of failing silently.
- Follow mode: brief camera stutter on the first drag that breaks follow (in-flight MapKit camera animation fights the gesture).
