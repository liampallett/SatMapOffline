# Planned features

Rough priority order. MVP (look angles + pass list from a pin) comes first.

## 1. Time slider / trip window (MVP)
**Why:** "I'm camping Fri–Sun, when can I get a signal?" is the actual user question.
**How:** `propagate` already takes any `Date`. Add a date range picker / slider, loop over it in steps, collect visibility windows.

## 2. Satellites + ground tracks on the map
**Why:** Shows what's overhead right now; strong demo visual.
**How:** Propagation runs offline from cached TLEs, so positions work without internet (only map tiles need it). One `Annotation` per satellite, refreshed on a timer; ground track = lat/lon sampled every minute, drawn as a `MapPolyline`.

## 3. Coverage heatmap with constellation layers
**Why:** Flashy, and shows where each constellation (and overlaps) covers.
**How:** Grid of points over the visible region; per time step, propagate each satellite once, then elevation-check every grid point. Colour cells by % of time covered, one colour per constellation, with layer toggles. Expensive (Starlink ≈ 9,000 sats): do last.

## 4. "Use my location" button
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
