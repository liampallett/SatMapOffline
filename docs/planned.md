# Planned features

Rough priority order.

**Done:** MVP (look angles, coverage %, live overhead/next-pass card), "Use my location" button, place search, satellites on the map (#2), Iridium + per-constellation colours/coverage/toggles, live coverage layer, cache-first loading, trip planner (#1), coverage map (#3, as the live coverage layer), stale-data warning (#6).

## ~~1. Trip planner + time slider~~ ✅ Done
Calendar button opens a sheet (start + duration, shows the end). The scan covers the whole trip; the card becomes a timeline strip per constellation plus a scrubber with play, 1×/2× speed and a jump-to-next-blackout button that replays the gap at 1 min/s and pauses when signal returns. Dropout line and gap edges are checked live, so they match the footprints on the map. Clearing the pin ends the trip.

## ~~2. Satellites on the map~~ ✅ Done
Canvas-drawn dots at display refresh rate, tap a dot or the card to follow (fly out to fit its footprint, track it, drag to stop), real footprint for the followed satellite, its ground path, follow card with live details. All-satellite paths were tried and dropped (too cluttered).

## ~~3. Coverage map~~ ✅ Done (as the live coverage layer)
Every enabled satellite's footprint, tinted per constellation, drawn live and scrubbable through a trip. A time-accumulated heatmap was dropped: the trip timeline answers "when will I have signal?" better.

## ~~4. "Use my location" button~~ ✅ Done
**Why:** GPS works with no signal, so it's the most off-grid feature in the app.
**How:** CoreLocation `CLLocationManager`, `NSLocationWhenInUseUsageDescription` in Info.plist, drop the pin at the result.

## 5. Pass notifications
**Why:** Schedule alerts before losing signal; local notifications need no internet.
**How:** `UNUserNotificationCenter` local notifications at the start of upcoming windows.

## ~~6. Data freshness label~~ ✅ Done
Yellow warning button top left once the oldest TLEs pass 3 days; tap for how old ("Satellite data is 2 weeks old") and what that means. Still to do: fold into notifications ("Last cached: 7 days ago. Open app to fetch new data").

## 7. "Prepare for trip" button
**Why:** Makes the offline cache a visible feature.
**How:** Call `loadTLEs` for every constellation group in one tap, show progress + last-updated time.

## 8. Globe view (distant: only if everything else is done)
**Why:** Showcase view: satellites floating at height around a spinnable Earth. MapKit can't place annotations at altitude, so this needs its own 3D scene.
**How:** Separate RealityKit view, swapped in by a toggle button at the top of the screen; hides the bottom bar entirely (layers/search/pin don't apply). Textured Earth sphere (NASA Blue Marble, public domain, bundled), one small sphere per satellite at ECEF ÷ 6371 (distance needn't be realistic), drag to spin, no zoom-in. Stretch: pin on the surface with lines to currently visible satellites.


## Another constellation (next)
Candidates: Starlink Direct to Cell (phones, T-Mobile T-Satellite; ~650 sats, tagged `[DTC]` on trackers like KeepTrack; check CelesTrak names carry the tag, since we need a name filter rather than the 10,000-sat Starlink group) or ORBCOMM (small IoT messaging constellation, plain `orbcomm` group).

## Polish (if time)
- Trip strip and gap summary come from a coarse scan (trip ÷ 1,440 steps), so long trips can miss gaps shorter than a step. Fix: finer scan off the main thread.
- Search: show "No results" instead of failing silently.
- Follow mode: brief camera stutter on the first drag that breaks follow (in-flight MapKit camera animation fights the gesture).
