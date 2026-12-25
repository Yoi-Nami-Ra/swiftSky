# Tasks: Off-Screen Arrow to the Central Star (034, SKY-40)

## Phase 1: Placement
- [x] T001 `OffScreenArrowPlacement`: disc test, centre→star ray, safe-area inset
- [x] T002 Placement tests: disc visible/tangent, eight directions ×
  wide/tall/square × 1×/2×/3× with collinearity, safe-area insets

## Phase 2: Rendering
- [x] T003 Arrow shaders + `OffScreenArrow` pipeline; `Renderer` aims it at
  the frame's `.star` body, draws it after the ship, under the jump fade
  and text; `--no-bodies` hides it
- [x] T004 `.tickets/40.yaml` to the post-024 scope; `CLAUDE.md` and
  `.specify/feature.json` to 034

## Phase 3: Verify (needs Mac)
- [ ] T005 Run `./Scripts/verify.sh` and the test suites (CI)
- [ ] T006 Fly away from the origin and back on iOS and macOS: arrow appears
  on the right edge, disappears as the star returns; `allocs=0` and frame
  budget on both platforms
  Open manual acceptance: this needs a Mac run (app/simulator on iOS and
  macOS), so no frame-time or allocation measurement is recorded yet. The
  constitution III before/after measurement for this hot-path change is
  part of T006 and stays open until that run happens; it is not claimed by
  CI or by the headless tests.
