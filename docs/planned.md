# Planned features

Rough priority order.

**Done:** MVP (look angles, coverage %, live overhead/next-pass card), "Use my location" button, place search, satellites on the map (#2), Iridium + Starlink DTC with per-constellation colours/coverage/toggles, live coverage layer, cache-first loading, trip planner (#1), coverage map (#3), gap notifications (#5), stale-data warning (#6), prepare-for-trip refresh (#7), app icon (incl. tinted).

**Now (the "wow" round, in this order):** #9 Home screen widget → #10 Live Activity → #8 Globe view. #9 and #10 share one widget extension target and one App Group, so build that plumbing once.

## ~~1. Trip planner + time slider~~ ✅ Done
Calendar button opens a sheet (start + duration, shows the end). The scan covers the whole trip; the card becomes a timeline strip per constellation plus a scrubber with play, 1×/2× speed and a jump-to-next-blackout button that replays the gap at 1 min/s and pauses when signal returns. Dropout line and gap edges are checked live, so they match the footprints on the map. Clearing the pin ends the trip.

## ~~2. Satellites on the map~~ ✅ Done
Canvas-drawn dots at display refresh rate, tap a dot or the card to follow (fly out to fit its footprint, track it, drag to stop), real footprint for the followed satellite, its ground path, follow card with live details. All-satellite paths were tried and dropped (too cluttered).

## ~~3. Coverage map~~ ✅ Done (as the live coverage layer)
Every enabled satellite's footprint, tinted per constellation, drawn live and scrubbable through a trip. A time-accumulated heatmap was dropped: the trip timeline answers "when will I have signal?" better.

## ~~4. "Use my location" button~~ ✅ Done
**Why:** GPS works with no signal, so it's the most off-grid feature in the app.
**How:** CoreLocation `CLLocationManager`, `NSLocationWhenInUseUsageDescription` in Info.plist, drop the pin at the result.

## ~~5. Gap notifications~~ ✅ Done
On a trip, local notifications 5 min before each no-signal gap for the enabled constellations ("Globalstar drops out in 5 min / No Globalstar from 14:20 until 14:36"). Fire with no signal; banners show in-app too. Cleared when the trip ends.

## ~~6. Data freshness label~~ ✅ Done
Yellow warning button top left once the oldest TLEs pass 3 days; tap for how old ("Satellite data is 2 weeks old") and what that means. Still to do: fold into notifications ("Last cached: 7 days ago. Open app to fetch new data").

## ~~7. Prepare for trip~~ ✅ Done
Folded into planning: Plan/Save force-refreshes every constellation's TLEs and rescans; the trip sheet shows how old the data is.

## 9. Home screen widget (next)
**Why:** Glanceable "signal now / next gap" without opening the app; works offline.
**How:**
- New Widget Extension target (File → New → Target → Widget Extension, tick "Include Live Activity" so #10 lives in the same target).
- App Group (Signing & Capabilities on BOTH targets, e.g. `group.space.liampallett.SatMapOffline`). The widget can't run the scan itself cheaply, so the app writes a small summary after each scan to `UserDefaults(suiteName:)`: pin name, per-constellation covered now + upcoming gaps (start/end) for the next ~24h.
- `TimelineProvider` builds one entry per coverage change from that summary, so the widget flips "Globalstar ✓ → No Globalstar until 14:36" on time with no app running. `WidgetCenter.shared.reloadAllTimelines()` after each scan.
- Small: per-constellation dots + next change. Medium: plus a mini timeline strip.

## 10. Live Activity / Dynamic Island
**Why:** During a trip, a lock-screen/Dynamic Island countdown: "Globalstar back in 12 min". Very iOS, on theme, offline.
**How:**
- `NSSupportsLiveActivities = YES` in the app's Info.plist.
- `ActivityAttributes` struct shared by app + extension (trip/pin as static attributes; ContentState = current status + next change date).
- Start with `Activity.request(...)` when a trip starts, `activity.update(...)` after scans/at gap edges while the app runs, `activity.end(...)` when the trip ends.
- Countdowns use `Text(timerInterval:)` / `Text(date, style: .timer)` so they tick on their own without updates. Offline = no push updates, so the state is "next change at X" and the text counts down to it.

## 8. Globe view (last, hard stop)
**Why:** Showcase view: satellites floating at height around a spinnable Earth. MapKit can't place annotations at altitude, so this needs its own 3D scene.
**How:** Separate RealityKit view, swapped in by a toggle button at the top of the screen; hides the bottom bar entirely (layers/search/pin don't apply). Textured Earth sphere (NASA Blue Marble, public domain, bundled), one small sphere per satellite at ECEF ÷ 6371 (distance needn't be realistic), drag to spin, no zoom-in. Stretch: pin on the surface with lines to currently visible satellites.

## Ideas parked
- AR "where do I point my phone?" view (ARKit `.gravityAndHeading`, satellites placed by az/el). Strong use case, not chosen tonight.

## ~~Another constellation~~ ✅ Done
Starlink Direct to Cell (the satellites phones talk to): CelesTrak `NAME=DTC` query, ~650 sats, cyan.

## Polish (if time)
- Trip strip and gap summary come from a coarse scan (trip ÷ 1,440 steps), so long trips can miss gaps shorter than a step. Fix: finer scan off the main thread.
- Search: show "No results" instead of failing silently.
- Follow mode: brief camera stutter on the first drag that breaks follow (in-flight MapKit camera animation fights the gesture).
