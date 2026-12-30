# Capture notes: iOS GPU Frame Capture Check (SKY-18)

Filled from the output of [probe.sh](probe.sh), following [quickstart.md](quickstart.md). Fields and
expected values are in [data-model.md](data-model.md) "Probe run". Text only; nothing else is committed.

## Header

- T001 verify result (`./Scripts/verify.sh`, branch `021-ios-gpu-frame-capture`, 2026-10-18): VERIFICATION PASSED, all stages green (exit 0)
- Date of run: 2026-10-18
- Xcode version: Xcode 27.0, build version 27A266a
- Build: Debug (built by probe.sh, scheme `swiftSky (iOS)`) (expected: Debug)
- Launch arguments: `--no-ship --no-debug-overlay` (expected: `--no-ship --no-debug-overlay`)
- Simulator (model, UDID, OS): iPhone 18 Pro, 17791BD4-BD96-45F0-B617-A325459BD30A, iOS 27.0
- Failure notice shown at launch (yes/no): no — the renderer encoded and presented frames throughout (186 presents in 10 s); the failure notice replaces the surface, so no frames would be drawn

## Counts (10 s)

- presents: 186
- draws: 187
- pipeline bindings: 187
- viewport changes: 0
- pipeline-state creations: 0
- buffer creations: 0

## Sample 1

- thread: #7, tid 0x40864c9, `com.swiftsky.frameLoop`
- pipeline address, label: 0x00000001041af180, `swiftSky.fullscreenQuad`
- vertex buffer address, label, offset, index, length: 0x00000001041af0c0, `swiftSky.quadVertices`, 0, 0, 32
- vertex buffer floats: -1 -1 1 -1 -1 1 1 1
- draw primitive type, start, count: 4 (triangle strip), 0, 4

## Sample 2 (5 s later, same run)

- thread: #7, tid 0x40864c9, `com.swiftsky.frameLoop`
- pipeline address, label: 0x00000001041af180, `swiftSky.fullscreenQuad`
- vertex buffer address, label, offset, index, length: 0x00000001041af0c0, `swiftSky.quadVertices`, 0, 0, 32
- vertex buffer floats: -1 -1 1 -1 -1 1 1 1
- draw primitive type, start, count: 4 (triangle strip), 0, 4
- same pipeline and buffer addresses as sample 1: yes (0x00000001041af180 and 0x00000001041af0c0 in both)

## Re-run with the counts check (2026-10-18)

`probe.sh` after it learned to check its own counts and print `=== TOTALS`; same simulator, Xcode and
launch arguments. Exit 0, `=== COUNTS PASSED`.

| Breakpoint | Locations (all resolved) | Hits over 10 s |
|------------|--------------------------|----------------|
| `pipeline_new` | 27 | 0 |
| `buffer_new` | 45 | 0 |
| `set_viewport` | 8 | 0 |
| `set_pipeline` | 14 | 191 |
| `draw` | 7 | 191 |
| `present` | 4 | 190 |

Both samples again bound `swiftSky.fullscreenQuad` and `swiftSky.quadVertices` (offset 0, index 0,
32 bytes, `-1 -1 1 -1 -1 1 1 1`), drew 4, 0, 4, and had equal addresses (new launch, so new addresses:
0x00000001045a3180 and 0x00000001045a30c0).

## macOS (SKY-19, 2026-11-04)

[probe-macos.sh](probe-macos.sh), the macOS twin of `probe.sh`, as committed with this record (the samples
attach to the process the counts checked; one launch): MacBook Pro 18,1 (Apple M1 Pro), macOS 27.2,
Xcode 27.0 (27A266a); Debug build, scheme `swiftSky (macOS)`, launched with `open -n` and
`--no-ship --no-debug-overlay`. Exit 0, `=== COUNTS PASSED`. The window was uncovered throughout.

| Breakpoint | Locations (all resolved) | Hits over 10 s |
|------------|--------------------------|----------------|
| `pipeline_new` | 63 | 0 |
| `buffer_new` | 63 | 0 |
| `set_viewport` | 15 | 0 |
| `set_pipeline` | 23 | 254 |
| `draw` | 15 | 254 |
| `present` | 5 | 253 |

`pipeline_new` and `buffer_new` resolving to 63 locations each is what lldb printed, not a copying slip
(the first run, on macOS 26.7 with the probe's earlier revision, also printed 63 and 63).

Samples, 5 s apart, on thread `com.swiftsky.frameLoop`: pipeline `swiftSky.fullscreenQuad` at
0x0000007976bdd800, vertex buffer `swiftSky.quadVertices` at 0x000000797801c000 (offset 0, index 0, length
32, `-1 -1 1 -1 -1 1 1 1`), draw 4 (triangle strip), 0, 4. Both samples have the same addresses.

Differences from iOS: the call lands on the GPU driver's encoder, `AGXG13XFamilyRenderContext`, not
`MTLSerializerRenderCommandEncoder`, so the SAMPLES breakpoints use any class name; attaching to the running
app needed no permission prompt. The debug layer's classes sit beside the driver's in the same patterns, and
only one layer is hit per call (counts equal presents). About 25 frames a second while attached: the
breakpoints slow the loop, as on iOS.

The first run (2026-11-03, macOS 26.7, the probe before it shared `probe-common.sh`) gave the same verdict:
394 presents, draws and pipeline bindings, 0 creations and viewport changes, the same labels and values.

## iOS re-run with the shared probe (SKY-19, 2026-11-04)

`probe.sh` after its move onto `probe-common.sh` (samples on the frame-loop thread, in the process the counts
checked): iPad Air 11-inch (M4) simulator, AF43981D-D1F6-464D-9A68-5E7A31055687, Xcode 27.0 (27A266a). Exit 0,
`=== COUNTS PASSED`. Locations 27, 53, 10, 15, 8, 4; hits 0, 0, 0, 205, 205, 205 (same order as the table
above). Both samples bound `swiftSky.fullscreenQuad` at 0x00000001026109c0 and `swiftSky.quadVertices` at
0x0000000102610900 (offset 0, index 0, 32 bytes, `-1 -1 1 -1 -1 1 1 1`) and drew 4, 0, 4.

## Both probes repaired and re-run (2026-12-25)

Both probes exited 1 on `main` (1d1d926). Three causes, each reproduced there; the count checks are unchanged:

- **Bodies drawn.** Since 024 the star system's five bodies are drawn too: 620 draws for 103 presents on
  macOS. Both probes now pass `--no-bodies`. `--no-background`, passed since SKY-35, is still needed: without
  it the space image is drawn instead of the quad the samples expect.
- **Attached during start-up (iOS).** lldb attached 4 s after launch, while the renderer was still being
  built: `pipeline_new` hit 2 and `present` 0. The probe now waits for the first presented frame.
- **Interrupt race (both).** `process interrupt` fails with "Process is not running" when it lands while lldb
  handles an auto-continue breakpoint, and `--batch` then skips `breakpoint list`, so no breakpoint had a
  location or a count. `probe_lldb.py` tries the stop again until it lasts.

After the repair, Xcode 27.3 (27C47), Debug builds, both probes run at the same time, exit 0,
`=== COUNTS PASSED`:

| Breakpoint | iOS locations | iOS hits | macOS locations | macOS hits |
|------------|------|------|------|------|
| `pipeline_new` | 27 | 0 | 63 | 0 |
| `buffer_new` | 53 | 0 | 63 | 0 |
| `set_viewport` | 10 | 0 | 15 | 0 |
| `set_pipeline` | 15 | 157 | 23 | 374 |
| `draw` | 8 | 156 | 15 | 374 |
| `present` | 4 | 156 | 5 | 373 |

- iOS: iPad Air 11-inch (M4) simulator, 7B254DB1-6DCE-4A73-ABC4-FFA68BAF37E6, iOS 27.3. Pipeline
  `swiftSky.fullscreenQuad` at 0x00000001041fc780, buffer `swiftSky.quadVertices` at 0x00000001041fc6c0.
- macOS 27.2.1, Apple silicon. Pipeline `swiftSky.fullscreenQuad` at 0x0000007b7e8e1800, buffer
  `swiftSky.quadVertices` at 0x0000007b7eab9c00.
- On both, both samples had the same addresses, offset 0, index 0, length 32, `-1 -1 1 -1 -1 1 1 1`, and
  drew 4, 0, 4.

The repaired probe still fails when it should: without `--no-bodies` the counts fail on both platforms
(612 draws for 101 presents on macOS), and on a process that presents nothing it exits 1 after the 60 s wait.
