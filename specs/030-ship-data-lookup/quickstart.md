# Quickstart / manual verification (030, SKY-99) — run on the Mac

1. `./Scripts/verify.sh` — builds, tests (including the new ship-table suite), the
   byte-identical resource checks.
2. Launch the instrumented build. The debug overlay's ship, order and cargo lines read as
   before; fly out, dock at Cradle, trade, undock — nothing visible has changed.
3. Fly past 6,000 units and press `j`: the jump aligns, transitions and arrives as in 029.
4. Frame summaries on no-input frames: `allocs=0`, and frame times within the usual
   budget — the state copy now carries the 32-slot table (research R2), so this is the
   before/after evidence Principle III asks for.
