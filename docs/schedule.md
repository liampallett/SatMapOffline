# HackSheffield11 schedule

Hacking closes **12:00 Sun**. Judging 13:00–17:00. A guide, not a contract: new ideas can come in, but each one asks "what does this displace?"

## Done by 02:00 (ahead of plan)
Satellites on the map, follow mode, live coverage layer, trip planner + playback + blackout replay, three constellations (Globalstar, Iridium, Starlink DTC), stale-data warning, prepare-for-trip refresh, gap notifications, search messages, app icon. The original heatmap slot (01:00–04:00) was freed by live coverage.

## The rest of the night

| Time | Work |
|---|---|
| 02:00 → 02:10 | Break |
| 02:10 → 03:15 | #9 Widget: extension target + App Group + app writes summary after each scan + timeline provider |
| 03:15 → 03:30 | Break (proper walk) |
| 03:30 → 04:45 | #10 Live Activity: attributes, start/update/end with the trip, lock screen + Dynamic Island layouts |
| 04:45 → 07:00 | #8 Globe view. **Hard stop 07:00**: if it's not demo-ready, it stays on a branch |
| 07:00 → 08:00 | Rest / nap if possible. Presenting 13:00–17:00 on zero sleep is the biggest risk left |
| 08:00 → 09:30 | Full demo run-through on the phone, fix only what breaks the demo path |
| **09:30** | **Feature freeze.** Bug fixes only from here |
| 09:30 → 11:30 | Devpost write-up, screenshots, 1–2 min demo video, README |
| **11:30** | **Submit** (not 11:59) |

**If running late, cut in this order:** Globe → Live Activity Dynamic Island polish (keep lock screen) → medium widget size. The widget is the cheapest and most demoable, so it goes first.

**Plumbing gotcha:** widget + Live Activity share one extension target and one App Group. Set that up once, carefully, at 02:10; it's where Xcode signing errors live.

**Demo path to protect:** launch offline from cache → pin a campsite → live coverage for 3 constellations → plan a trip → play / jump to blackout → notification → widget on home screen → Live Activity on lock screen → (globe if it made it).
