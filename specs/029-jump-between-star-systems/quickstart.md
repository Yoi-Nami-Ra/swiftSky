# Quickstart / manual verification (029, SKY-55) — run on the Mac

1. `./Scripts/verify.sh` — builds, tests, byte-identical sprite checks.
2. Launch (instrumented build for frame summaries). Tap far from the star to fly out;
   the debug overlay `pos` shows distance — get past 6,000 units from origin.
3. Press `j`: ship turns to face Vesper's map direction, transition plays, arrival at
   Vesper's edge heading inward; Lantern/Sorrel replace Haven's bodies.
4. Fly out past 6,000 again, press `j`: back to Haven (first neighbour). Check frame
   summaries around both jumps stay within budget, no allocation spike.
5. Enable Reduce Motion (iOS Settings / macOS Accessibility), repeat: short fade only.
6. Press `j` inside the radius and while docked: nothing happens (rejected).
