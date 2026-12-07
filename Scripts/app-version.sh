#!/bin/sh
# swiftSky app version: the one place it is read and changed.
#
# The version lives in MARKETING_VERSION, set once per target and configuration in the Xcode project
# (four entries); both Info.plists take CFBundleShortVersionString from it as $(MARKETING_VERSION).
# The tickets skill reads and bumps it through this script (`app-version:` in .tickets/project.yaml):
# each phase there names the version that opens it, and `/tickets start <phase>` sets it.
#
# Usage:  ./Scripts/app-version.sh             print the version (X.Y.Z)
#         ./Scripts/app-version.sh set X.Y.Z   set it; it must be higher than the current one
#
# Exits 1 when the four entries disagree, or a new version is malformed or not higher.

set -eu

cd "$(dirname "$0")/.."

PROJECT=swiftSky.xcodeproj/project.pbxproj

current() {
    versions=$(sed -n 's/^[[:space:]]*MARKETING_VERSION = \(.*\);$/\1/p' "$PROJECT" | sort -u)
    count=$(printf '%s\n' "$versions" | grep -c . || true)
    if [ "$count" -ne 1 ]; then
        printf 'MARKETING_VERSION disagrees across targets in %s: %s\n' "$PROJECT" \
            "$(printf '%s' "$versions" | tr '\n' ' ')" >&2
        exit 1
    fi
    printf '%s\n' "$versions"
}

case "${1:-}" in
    "")
        current
        ;;
    set)
        new=${2:-}
        if ! printf '%s' "$new" | grep -Eq '^[0-9]+\.[0-9]+\.[0-9]+$'; then
            printf 'not an X.Y.Z version: %s\n' "$new" >&2
            exit 1
        fi
        old=$(current)
        # Higher means later in a version sort and not equal.
        if [ "$new" = "$old" ] || [ "$(printf '%s\n%s\n' "$old" "$new" | sort -V | tail -n 1)" != "$new" ]; then
            printf 'version %s is not higher than %s\n' "$new" "$old" >&2
            exit 1
        fi
        sed -i '' "s/^\([[:space:]]*MARKETING_VERSION = \).*;\$/\1$new;/" "$PROJECT"
        printf 'wrote %s (MARKETING_VERSION %s → %s)\n' "$PROJECT" "$old" "$new"
        ;;
    *)
        printf 'usage: %s [set X.Y.Z]\n' "$0" >&2
        exit 1
        ;;
esac
