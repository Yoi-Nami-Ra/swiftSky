# Quickstart: Central Planet and Off-Screen Arrow (034)

1. `./Scripts/verify.sh` — build and tests on macOS and iOS.
2. Launch: the planet sits at the origin, 200 units across. Order a point
   far away (several thousand units): the planet leaves the screen and an
   amber arrow appears on the edge towards it, clear of the safe area.
3. Order a point back at the origin: the arrow tracks along the edge and
   disappears as soon as the planet's disc re-enters the screen.
4. Repeat on iOS and macOS, including a landscape iPhone shape (safe area).
5. Instrumented build frame summaries: `allocs=0` (011 check 25), frame
   times within budget, both platforms.
