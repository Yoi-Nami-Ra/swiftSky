# Quickstart: Engine and Thruster Flames (031)

1. `./Scripts/verify.sh` — build and tests on macOS and iOS.
2. Launch, order a distant point: thrusters (turn), main plume (burn), thrusters
   (flip), main plume (brake), quiet at rest. Record or screenshot the four phases.
3. Launch with `--debug-ship-spin`: thrusters fire while the spin speeds up, then
   go quiet at the top rate.
4. Enable Reduce Motion: repeat step 2 — flames steady, intensity still readable.
5. Instrumented build frame summaries: `allocs=0` on no-input frames, frame times
   within budget while flames fire, both platforms.
