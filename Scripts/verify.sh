#!/bin/sh
# swiftSky verification (FR-019a).
#
# Builds every destination and runs the headless test suite, then checks that the instrumented macOS
# build (Scripts/build-instrumented.sh) carries the instrumentation and plain Release does not (019);
# the Release check includes the debug overlay's cargo labels and `--no-debug-cargo` (022).
# Takes no arguments and needs no setup beyond a clean clone. Exits non-zero if any stage fails. It is
# the CI job body, verbatim: the `verify` workflow (.github/workflows/verify.yml, spec 018) checks out
# the commit, makes sure the Metal toolchain is there, and runs this file (constitution v1.1.0,
# Principle II; see .github/CI.md).
#
# Usage:  ./Scripts/verify.sh

set -eu

cd "$(dirname "$0")/.."

status=0
pending=""

section() {
    printf '\n\033[1m==> %s\033[0m\n' "$1"
}

fail() {
    printf '\033[31mFAIL\033[0m %s\n' "$1"
    status=1
}

pass() {
    printf '\033[32mPASS\033[0m %s\n' "$1"
}

# ---------------------------------------------------------------------------
# Stage runner. A stage passes only if it exits 0 AND emits no `warning:` line.
#
# The warning gate is what enforces SC-015's "zero strict-concurrency warnings". It lives here rather
# than as `.treatAllWarnings(as: .error)` in Package.swift because that setting cannot coexist with the
# `-suppress-warnings` Xcode passes to package targets — it broke both app builds outright and, in
# doing so, hid the very concurrency violations it was added to catch. See the SC-015 note in
# Package.swift. This gate covers the SwiftPM and xcodebuild paths alike, which that setting could not.
#
# Matching is case-sensitive on purpose: compiler diagnostics are lowercase `warning:`, while
# xcodebuild's own operational chatter ("WARNING: Using the first of multiple matching destinations")
# is uppercase and is not a code defect.
#
# ONE build-system diagnostic is exempt, matched as a whole line and for this bundle only:
#
#   warning: missing creator for mutated node: ('<repo>/.build/out/Products/<config>/swiftSky_SwiftSkyRendering.bundle/Contents/MacOS')
#
# It comes from swiftbuild (Xcode 27.0 RC 27A266a, Swift 6.4), not the compiler, and it is not a code
# defect. A resource bundle whose Sources phase compiles `.metal` is treated as a binary-bearing product,
# so its CodeSign task declares $(EXECUTABLE_FOLDER_PATH) — Contents/MacOS — as a node it mutates. A
# resource bundle has no executable, so no task creates that folder, and swiftbuild warns. It is not
# caused by how Package.swift declares the resource: a minimal package with one `.metal` resource warns
# identically whether the file is implicit or `.process`-ed, and one with a `.txt` resource does not.
# The only source-level ways to avoid it change the shader pipeline itself (ship a precompiled
# .metallib, or compile shader source at runtime), which is not worth trading for a build-log line.
# Upstream fix swiftlang/swift-build#1789 was closed unmerged. Delete this exemption once a toolchain
# builds clean without it. See quickstart.md check 28.
KNOWN_BUILD_SYSTEM_WARNING="^warning: missing creator for mutated node: \('[^']*/swiftSky_SwiftSkyRendering\.bundle/Contents/MacOS'\)\$"

run_stage() {
    label=$1
    shift
    log=$(mktemp)
    if "$@" >"$log" 2>&1; then
        warnings=$(grep 'warning:' "$log" | grep -Ev "$KNOWN_BUILD_SYSTEM_WARNING" || true)
        if [ -n "$warnings" ]; then
            fail "$label — exited 0 but emitted warnings (SC-015 requires zero)"
            printf '%s\n' "$warnings" | sort -u | sed 's/^/       /'
        else
            pass "$label"
        fi
    else
        fail "$label"
        sed 's/^/       /' "$log"
    fi
    rm -f "$log"
}

# ---------------------------------------------------------------------------
# Preflight — the Metal toolchain.
#
# Xcode 26 ships the Metal compiler as a separately downloadable component, so a machine can have a
# complete Xcode and a clean clone and still not have `metal`. That is the one prerequisite this
# script cannot satisfy for itself, so it is checked first and named plainly.
#
# It is checked at all because the resulting failure is actively misleading. With no Metal compiler,
# SwiftPM stops treating Shaders.metal as a compilable resource ("found 1 file(s) which are
# unhandled"), so it emits no resource bundle, so `Bundle.module` is never synthesised — and the build
# dies in Renderer.swift with "type 'Bundle' has no member 'module'". Every stage below fails, and the
# first error points at a source file that is not wrong.
#
# `xcrun -f metal` is NOT sufficient here: the shim resolves to a path even when the toolchain behind
# it is absent. The tool has to actually be executed.
# ---------------------------------------------------------------------------
section "Preflight: Metal toolchain"
if xcrun metal --version >/dev/null 2>&1; then
    pass "metal compiler available"
else
    fail "metal compiler unavailable"
    printf '\n'
    printf '  The Metal toolchain is not installed, so Shaders.metal cannot be compiled.\n'
    printf '  Stopping here: every stage below would fail, and the first error would\n'
    printf '  misleadingly name Sources/SwiftSkyRendering/Renderer.swift.\n\n'
    printf '  Install it, then re-run this script:\n\n'
    printf '      xcodebuild -downloadComponent MetalToolchain\n\n'
    printf '\033[31mVERIFICATION FAILED\033[0m\n'
    exit 1
fi

# ---------------------------------------------------------------------------
# The ship image (007 FR-002, SC-008a). design/sprites/ship.png is the source of truth; the rendering
# layer ships a copy because SwiftPM resources must live inside the target's directory. A copy that
# drifts from the design is a failure. To fix it, copy the design file over the bundled one:
#
#     cp design/sprites/ship.png Sources/SwiftSkyRendering/Resources/ship.png
#
# The same holds for the hostile ship's npc-ship.png (SKY-63).
# ---------------------------------------------------------------------------
section "Ship image matches the design file"
ship_image_matches() {
    cmp -s design/sprites/ship.png Sources/SwiftSkyRendering/Resources/ship.png
}
run_stage "Sources/SwiftSkyRendering/Resources/ship.png is byte-identical to design/sprites/ship.png" \
    ship_image_matches

npc_ship_image_matches() {
    cmp -s design/sprites/npc-ship.png Sources/SwiftSkyRendering/Resources/npc-ship.png
}
run_stage "Sources/SwiftSkyRendering/Resources/npc-ship.png is byte-identical to design/sprites/npc-ship.png" \
    npc_ship_image_matches

# ---------------------------------------------------------------------------
# The body sprites (024 FR-011, SKY-87's art). design/sprites/{star,planet,station}.png are the
# source of truth; the rendering layer ships copies, exactly as the ship's image does. A copy that
# drifts from the design is a failure. To fix it, copy the design file over the bundled one:
#
#     cp design/sprites/star.png Sources/SwiftSkyRendering/Resources/star.png
#     cp design/sprites/planet.png Sources/SwiftSkyRendering/Resources/planet.png
#     cp design/sprites/station.png Sources/SwiftSkyRendering/Resources/station.png
#
# Each file is its own stage so a failure names the file (024 research R9, quickstart check 11c).
# ---------------------------------------------------------------------------
section "Body sprites match the design files"
star_sprite_matches() {
    cmp -s design/sprites/star.png Sources/SwiftSkyRendering/Resources/star.png
}
run_stage "Sources/SwiftSkyRendering/Resources/star.png is byte-identical to design/sprites/star.png" \
    star_sprite_matches

planet_sprite_matches() {
    cmp -s design/sprites/planet.png Sources/SwiftSkyRendering/Resources/planet.png
}
run_stage "Sources/SwiftSkyRendering/Resources/planet.png is byte-identical to design/sprites/planet.png" \
    planet_sprite_matches

station_sprite_matches() {
    cmp -s design/sprites/station.png Sources/SwiftSkyRendering/Resources/station.png
}
run_stage "Sources/SwiftSkyRendering/Resources/station.png is byte-identical to design/sprites/station.png" \
    station_sprite_matches

jump_sprite_matches() {
    cmp -s design/sprites/jump.png Sources/SwiftSkyRendering/Resources/jump.png
}
run_stage "Sources/SwiftSkyRendering/Resources/jump.png is byte-identical to design/sprites/jump.png" \
    jump_sprite_matches

projectile_sprite_matches() {
    cmp -s design/sprites/projectile.png Sources/SwiftSkyRendering/Resources/projectile.png
}
run_stage "Sources/SwiftSkyRendering/Resources/projectile.png is byte-identical to design/sprites/projectile.png" \
    projectile_sprite_matches

hit_sprite_matches() {
    cmp -s design/sprites/hit.png Sources/SwiftSkyRendering/Resources/hit.png
}
run_stage "Sources/SwiftSkyRendering/Resources/hit.png is byte-identical to design/sprites/hit.png" \
    hit_sprite_matches

explosion_sprite_matches() {
    cmp -s design/sprites/explosion.png Sources/SwiftSkyRendering/Resources/explosion.png
}
run_stage "Sources/SwiftSkyRendering/Resources/explosion.png is byte-identical to design/sprites/explosion.png" \
    explosion_sprite_matches

canister_sprite_matches() {
    cmp -s design/sprites/canister.png Sources/SwiftSkyRendering/Resources/canister.png
}
run_stage "Sources/SwiftSkyRendering/Resources/canister.png is byte-identical to design/sprites/canister.png" \
    canister_sprite_matches

# ---------------------------------------------------------------------------
# The space background (SKY-35). design/backgrounds/space.jpg is the source of truth. To fix a copy
# that drifted:
#
#     cp design/backgrounds/space.jpg Sources/SwiftSkyRendering/Resources/space.jpg
# ---------------------------------------------------------------------------
section "Background image matches the design file"
background_image_matches() {
    cmp -s design/backgrounds/space.jpg Sources/SwiftSkyRendering/Resources/space.jpg
}
run_stage "Sources/SwiftSkyRendering/Resources/space.jpg is byte-identical to design/backgrounds/space.jpg" \
    background_image_matches

# ---------------------------------------------------------------------------
# The iOS app icon (SKY-13). design/icons/app-icon-ios-{background,foreground}.png are the source of
# truth; Apps/iOS/AppIcon.icon (an Icon Composer file) holds copies of both as its two layers. A layer
# that drifts from the design is a failure. To fix it, copy the design files over the layers:
#
#     cp design/icons/app-icon-ios-background.png design/icons/app-icon-ios-foreground.png \
#         Apps/iOS/AppIcon.icon/Assets/
# ---------------------------------------------------------------------------
section "iOS app icon layers match the design files"
ios_icon_layers_match() {
    cmp -s design/icons/app-icon-ios-background.png Apps/iOS/AppIcon.icon/Assets/app-icon-ios-background.png &&
        cmp -s design/icons/app-icon-ios-foreground.png Apps/iOS/AppIcon.icon/Assets/app-icon-ios-foreground.png
}
run_stage "Apps/iOS/AppIcon.icon/Assets layers are byte-identical to design/icons/app-icon-ios-*.png" \
    ios_icon_layers_match

# ---------------------------------------------------------------------------
# The macOS app icon (SKY-14). design/icons/app-icon-macos.png is the source of truth; the Icon
# Composer file Apps/macOS/AppIcon.icon holds a copy as its one layer. A copy that drifts from the
# design is a failure. To fix it, copy the design file over the one in the icon:
#
#     cp design/icons/app-icon-macos.png Apps/macOS/AppIcon.icon/Assets/app-icon-macos.png
# ---------------------------------------------------------------------------
section "macOS app icon matches the design file"
macos_icon_matches() {
    cmp -s design/icons/app-icon-macos.png Apps/macOS/AppIcon.icon/Assets/app-icon-macos.png
}
run_stage "Apps/macOS/AppIcon.icon/Assets/app-icon-macos.png is byte-identical to design/icons/app-icon-macos.png" \
    macos_icon_matches

# ---------------------------------------------------------------------------
# The app version. MARKETING_VERSION in the Xcode project is the only copy: Scripts/app-version.sh
# reads it and fails when the targets disagree, and both Info.plists must take it as
# $(MARKETING_VERSION) rather than a version of their own. The tickets skill bumps it when a phase
# opens (.tickets/project.yaml `phases:`).
# ---------------------------------------------------------------------------
section "App version has one source"
app_version_single_source() {
    ./Scripts/app-version.sh >/dev/null || return 1
    for plist in Apps/iOS/Info.plist Apps/macOS/Info.plist; do
        if ! grep -A1 '<key>CFBundleShortVersionString</key>' "$plist" | grep -q '<string>$(MARKETING_VERSION)</string>'; then
            printf '%s: CFBundleShortVersionString is not $(MARKETING_VERSION)\n' "$plist"
            return 1
        fi
    done
    return 0
}
run_stage "every target reads one MARKETING_VERSION" app_version_single_source

# ---------------------------------------------------------------------------
# Layer libraries — build for the host, which covers all three layer targets.
# ---------------------------------------------------------------------------
# --explicit-target-dependency-import-check=error is REQUIRED, not optional. Without it SwiftPM
# reports a forbidden cross-layer import as a warning and exits 0, which would make FR-013's boundary
# advisory instead of enforced. This flag is what makes SC-009 hold.
IMPORT_CHECK="--explicit-target-dependency-import-check=error"

# --build-system swiftbuild is REQUIRED, not a preference. SwiftPM's default `native` build system does
# not compile `.metal` sources: it reports Shaders.metal as an unhandled file, emits no resource bundle,
# and so `Bundle.module` is never synthesised — the build then dies in Renderer.swift with "type
# 'Bundle' has no member 'module'", naming a file that is not wrong. `swiftbuild` (the same build system
# Xcode drives) compiles it correctly. research.md R1's verification of SwiftPM `.metal` support holds
# for this build system only.
BUILD_SYSTEM="--build-system swiftbuild"

section "Building layer libraries (macOS host, layer boundary enforced)"
run_stage "swift build (layer boundary enforced)" \
    swift build $BUILD_SYSTEM $IMPORT_CHECK

# ---------------------------------------------------------------------------
# Headless test suite — no GPU, no simulator, no app host (FR-017, SC-007).
# ---------------------------------------------------------------------------
section "Running headless test suite"

# "Headless" is checked here rather than trusted (002 research.md R7). The rendering tests link
# Metal, which is fine, but a test that creates a device, queue, buffer or texture needs a GPU and
# would quietly pass on a developer's Mac while being meaningless — or failing — on a GPU-less
# runner. Any such call anywhere under Tests/ fails the run, and the offending lines are printed.
headless_guard() {
    # Method calls only (a leading `.`), so a test helper that happens to share a name cannot trip it.
    if grep -rnE 'MTLCreateSystemDefaultDevice|\.makeCommandQueue\(|\.makeBuffer\(|\.makeTexture\(' Tests/; then
        return 1
    fi
    return 0
}
run_stage "tests create no Metal device, queue, buffer or texture" headless_guard

run_stage "swift test" \
    swift test $BUILD_SYSTEM $IMPORT_CHECK

# ---------------------------------------------------------------------------
# App targets. Present only once the Xcode project exists (T004).
#
# This stage is announced as PENDING rather than silently skipped: a verification script that reports
# success for work it never attempted is worse than one that admits the gap.
# ---------------------------------------------------------------------------
section "Building app targets (iOS + macOS)"
if [ -d swiftSky.xcodeproj ]; then
    build_app() {  # $1=scheme  $2=destination
        run_stage "xcodebuild $1" \
            xcodebuild build -project swiftSky.xcodeproj -scheme "$1" \
            -configuration Debug -destination "$2" \
            CODE_SIGNING_ALLOWED=NO -quiet
    }
    build_app 'swiftSky (macOS)' 'platform=macOS'
    build_app 'swiftSky (iOS)' 'generic/platform=iOS Simulator'

    # -----------------------------------------------------------------------
    # The instrumented build and plain Release, macOS (019 FR-008, FR-009).
    #
    # The instrumented build — Release plus the instrumentation condition on the command line,
    # Scripts/build-instrumented.sh — is the one every frame-time and allocation measurement is taken
    # with. It replaced the Profiling configuration, which silently carried no instrumentation at all
    # (011 research R1), so it is checked on every run: its executable must contain the frame summary's
    # text. Plain Release must contain none of the instrumentation (001 check 27, SC-004a); it is built
    # into its own folder so the two Release builds never overwrite each other. Both checks read the
    # built executable only: nothing is launched and no log is read.
    #
    # Both builds pass CLANG_MODULES_PRUNE_AFTER=0 (the instrumented one inside its script). Xcode
    # otherwise prunes each folder's explicit-module cache of .pcm files unread for four days, which an
    # unchanged checkout never reads; the next relinking build then fails here on dsymutil's
    # `warning: …/SDKExplicitPrecompiledModules/<Module>-….pcm: No such file or directory`, every run,
    # until the folder is deleted (019 research R10). The setting governs cache upkeep only, not the
    # code compiled.
    # -----------------------------------------------------------------------
    section "Instrumented and Release builds (macOS)"
    instrumented_has_instrumentation() {
        app=$(./Scripts/build-instrumented.sh macos) || return 1
        if strings -a "$app/Contents/MacOS/swiftSky" | grep -q 'dropped='; then
            return 0
        fi
        printf 'no frame-summary text (dropped=) in %s\n' "$app/Contents/MacOS/swiftSky"
        return 1
    }
    run_stage "instrumented macOS build carries the instrumentation" \
        instrumented_has_instrumentation

    release_has_no_instrumentation() {
        xcodebuild build -project swiftSky.xcodeproj -scheme 'swiftSky (macOS)' \
            -configuration Release -destination 'platform=macOS' \
            -derivedDataPath .build/release-check CLANG_MODULES_PRUNE_AFTER=0 \
            CODE_SIGNING_ALLOWED=NO -quiet || return 1
        found=$(strings -a .build/release-check/Build/Products/Release/swiftSky.app/Contents/MacOS/swiftSky |
            grep -E 'skipped=|dropped=|worst=|SWIFTSKY_INSTRUMENTATION|no-debug-cargo|hold    | cargo  free |debug-docked|debug-shields|debug shields|debug-gun|debug gun|projectile hit|boost status=|debug-jump-fuel|debug-chart|no-save|reset-save|no-bodies|no-background|no-pause-hud|market open|screen leave applied' || true)
        if [ -n "$found" ]; then
            printf 'instrumentation found in the Release executable:\n%s\n' "$found"
            return 1
        fi
        return 0
    }
    run_stage "Release macOS build carries no instrumentation (001 check 27)" \
        release_has_no_instrumentation
else
    printf '\033[33mPENDING\033[0m swiftSky.xcodeproj does not exist yet (task T004).\n'
    printf '        App-target builds are NOT covered by this run.\n'
    pending="app-targets"
fi

# ---------------------------------------------------------------------------
section "Summary"
if [ "$status" -ne 0 ]; then
    printf '\033[31mVERIFICATION FAILED\033[0m\n'
    exit 1
fi

if [ -n "$pending" ]; then
    printf '\033[33mVERIFICATION INCOMPLETE\033[0m — everything runnable passed, but: %s\n' "$pending"
    printf 'Exiting 0 because no executed stage failed. Re-run once T004 lands for full coverage.\n'
    exit 0
fi

printf '\033[32mVERIFICATION PASSED\033[0m — all stages green.\n'
exit 0
