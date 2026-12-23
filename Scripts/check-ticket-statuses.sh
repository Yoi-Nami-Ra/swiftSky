#!/bin/sh
# Fails when a ticket has a status that may not be on `main`. Work statuses (in-progress, in-review, qa,
# released) live on branches only. A step of the required `verify` check (.github/CI.md), and not part of
# verify.sh, which also runs in the middle of a ticket's work.
#
# Usage:  ./Scripts/check-ticket-statuses.sh

set -eu

cd "$(dirname "$0")/.."

status=0
for file in .tickets/[0-9]*.yaml; do
    # Top-level key only: description text is indented. A trailing comment and quotes are allowed.
    value=$(sed -n 's/^status:[[:space:]]*//p' "$file" | sed 's/[[:space:]]*#.*$//; s/[[:space:]]*$//' | tr -d "\"'")
    case $value in
        idea | refine | ready | dropped | done) ;;
        *)
            printf 'FAIL %s: status "%s" may not be on main (allowed: idea, refine, ready, dropped, done)\n' \
                "$file" "$value"
            status=1
            ;;
    esac
done

[ "$status" -ne 0 ] || printf 'PASS every ticket status may be on main\n'
exit "$status"
