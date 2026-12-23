#!/bin/bash
# Prints `true` when a pull request's head needs no build or scan, else `false` (.github/CI.md):
#
#   1. the whole pull request changes only files in `.tickets/`, or
#   2. only `.tickets/` changed since an earlier commit of the pull request whose checks all passed.
#
# Reasons go to stderr. Anything unclear is `false`, so the full checks run. Needs the full history, `gh`,
# GH_TOKEN and GITHUB_REPOSITORY.
#
# Usage:  Scripts/ci-tickets-only.sh <base sha> <head sha>

set -euo pipefail

base=$1
head=$2

# The required checks, plus `CodeQL`, which fails on new alerts while the `analyze` jobs still pass.
checks='["verify","analyze (actions)","analyze (c-cpp)","analyze (swift)","dependency-review","CodeQL"]'

# --no-renames: a file moved into .tickets/ also counts as deleted where it was.
# An empty diff is not "tickets only", so an empty commit on a pull request with code cannot skip by itself.
tickets_only() {
    local files
    files=$(git diff --no-renames --name-only "$1" "$head") || return 1
    [ -n "$files" ] && ! grep -qv '^\.tickets/' <<<"$files"
}

all_passed() {
    local passed
    passed=$(gh api "repos/$GITHUB_REPOSITORY/commits/$1/check-runs?filter=latest&per_page=100" |
        jq --argjson names "$checks" '
            .check_runs as $runs
            | all($names[]; . as $name
                | [$runs[] | select(.name == $name) | .conclusion]
                | length > 0 and all(.[]; . == "success"))') || return 1
    [ "$passed" = true ]
}

fork=$(git merge-base "$base" "$head")
if tickets_only "$fork"; then
    echo "The pull request changes only .tickets/." >&2
    echo true
    exit
fi

# Walk back from the head's parent while everything since that commit is tickets only.
for commit in $(git rev-list --first-parent "$fork..$head" | tail -n +2); do
    tickets_only "$commit" || break
    if all_passed "$commit"; then
        echo "Only .tickets/ changed since $commit, whose checks all passed." >&2
        echo true
        exit
    fi
done

echo "Full checks needed." >&2
echo false
