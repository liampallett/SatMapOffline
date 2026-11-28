# Planned features

Rough priority order.

**Done:** MVP (look angles, coverage %, live overhead/next-pass card), "Use my location" button, place search, satellites on the map (#2), Iridium + per-constellation colours/coverage/toggles, live coverage layer, cache-first loading.

## 1. Trip planner + time slider (in progress)
**Why:** "I'm camping Fri–Sun, when can I get a signal?" is the actual user question.
**How:**
- ✅ `timeOffset` plumbing: overlay, card, follow mode and scan all use "now + offset" (0 = live).
- Trip creator: 4th button in the bottom bar (calendar). Sheet with start date/time + duration, showing the computed end ("Ends Sun 30 Nov, 16:00"). Scan runs over the trip instead of the next 12h.
- Trip mode: the card becomes the scrubber, with a coverage timeline strip showing when you do and don't have signal.
- Clear the pin (needed to get back out of a pin-based state).
- "When will I be disconnected?": the scan already marks each time step covered/not, so runs of uncovered steps become a list of no-signal gaps per constellation.
- Scrubber slider across the trip sets `timeOffset`: map, live coverage and card show that moment.
- Later (#3): trip heatmap = the same per-step coverage, accumulated over a grid.

## ~~2. Satellites on the map~~ ✅ Done
Canvas-drawn dots at display refresh rate, tap a dot or the card to follow (fly out to fit its footprint, track it, drag to stop), real footprint for the followed satellite, its ground path, follow card with live details. All-satellite paths were tried and dropped (too cluttered).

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
