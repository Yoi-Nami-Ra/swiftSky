# Tasks: Central Planet and Off-Screen Arrow (034, SKY-40)

## Phase 1: Logic
- [x] T001 `CentralPlanet` constants (origin, 200 units), no state
- [x] T002 Headless test pinning the landmark values

## Phase 2: Rendering
- [x] T003 `BodySprites.encodePlanet` through the 024 planet texture;
  `Renderer` draws it after the bodies, below the ship; `--no-bodies` hides it
- [x] T004 `OffScreenArrowPlacement`: disc test, centre→planet ray, safe-area inset
- [x] T005 Arrow shaders + `OffScreenArrow` pipeline; `Renderer` draws it
  after the ship, under the jump fade and text
- [x] T006 Placement tests: disc visible/tangent, eight directions,
  wide/tall/square at 1×/2×/3×, safe-area insets
- [x] T007 `CLAUDE.md` and `.specify/feature.json` to 034

## Phase 3: Verify (needs Mac)
- [ ] T008 Run `./Scripts/verify.sh` and the test suites (CI)
- [ ] T009 Fly away from the origin and back on iOS and macOS: arrow appears
  on the right edge, disappears as the planet returns; `allocs=0` and frame
  budget on both platforms
