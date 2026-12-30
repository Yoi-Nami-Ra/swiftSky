# CI and repository validation

All of it runs on GitHub-hosted runners, which are free for public repositories.

| Check | File | Runs on | When |
|---|---|---|---|
| `verify` (`./Scripts/verify.sh`) | `workflows/verify.yml` | `xcode-27`, Xcode 27.2 | push to `main`, pull request, by hand |
| CodeQL: `actions`, `c-cpp`, `swift` | `workflows/codeql.yml` | `actions` on `ubuntu-latest`; `c-cpp` and `swift` on `macos-26`, Xcode 26.5 | push to `main`, pull request, weekly, by hand |
| Dependency review | `workflows/dependency-review.yml` | `ubuntu-latest` | pull request |
| Dependabot version updates (actions) | `dependabot.yml` | GitHub | weekly |

`verify.yml` first checks the ticket statuses (see "Tickets"), makes sure the Metal toolchain is there, then
runs the script.

CodeQL supports Swift up to 6.3, so its Swift job builds with Xcode 26. The `c-cpp` job traces the same
build, because the C code compiles only with `SWIFTSKY_INSTRUMENTATION` (set by the Debug build) and needs
Apple's headers. Both build only the macOS app, so **the tests, iOS-only code (the `#if os(iOS)` blocks
and the `#else` branches of `#if os(macOS)`) and the Metal shader are not scanned**. It also means macOS
app code must compile with both Xcode 26.5 and Xcode 27: a newer Swift feature or SDK API would pass
`verify` and fail CodeQL.

## Merge rule

A pull request is merged only when its checks **passed for its current head**: not while one is red,
cancelled, queued or missing. GitHub enforces it (SKY-102): the ruleset on `main` has both of these.

- Required status checks, by name, from GitHub Actions: `verify`, `analyze (actions)`, `analyze (c-cpp)`,
  `analyze (swift)` and `dependency-review`. The branch need not be up to date with `main` first.
- The **Require code scanning results** rule for CodeQL, blocking on errors and on security alerts of high
  severity or above. The `analyze` jobs can pass while there are new alerts; this rule blocks on them, and
  while an analysis is still running. The combined `CodeQL` check is not a substitute: it has shown success
  while `analyze (swift)` was still running.

Every one of these workflows runs on every pull request against `main` (no path filters), so a required
check is never missing for a reason other than a failed or unapproved run. A new path filter would make a
required check wait forever. That is why a ticket-only change skips steps inside the jobs, not the jobs.

A pull request labelled `manual-test` also needs the label `manual-test-passed` before it is merged. GitHub
does not enforce this one; see "Manual tests" in `CLAUDE.md`.

A pull request runs its own copy of the workflows and `Scripts/verify.sh`, so read its changes to
`.github/` and `Scripts/` before trusting its checks.

## Tickets

**Statuses on `main`**: every ticket is `idea`, `refine`, `ready`, `dropped` or `done`. `verify` runs
`Scripts/check-ticket-statuses.sh` first and fails on any other status, so a ticket's pull request sets it
to `done` before merging.

**Ticket-only changes skip the build and the macOS scans.** `Scripts/ci-tickets-only.sh` decides, on pull
requests only:

1. the whole pull request changes nothing outside `.tickets/`, or
2. nothing outside `.tickets/` changed since an earlier commit of the pull request on which every required
   check and `CodeQL` passed.

`verify` then checks only the ticket statuses. `analyze (c-cpp)` and `analyze (swift)` upload an empty
SARIF under their usual categories instead of scanning: no code in those languages changed, and the
code-scanning rule still sees the configurations it expects from `main`. `analyze (actions)` and
`dependency-review` take seconds and always run. If the earlier checks were red,
cancelled or still running, or the script fails, everything runs in full. Pushing before the earlier run
ends cancels it, so wait for green first. Pushes to `main` always run in full, so code scanning keeps an
up-to-date baseline.

## Repository settings

These are not in the tree. As of 2026-11-29:

- Ruleset `main: pull requests only`: every change to `main`, ticket-only commits included, goes through
  a pull request (no approval needed) whose required checks and code scanning results pass (see "Merge
  rule"); force pushes and deleting the branch are blocked; nobody can bypass it. There is no classic branch protection.
- Secret scanning with push protection, Dependabot alerts and security updates, and private vulnerability
  reporting are on.
- CodeQL "default setup" is off (`codeql.yml` is the advanced setup).
- Workflows from forks need approval for all external contributors, so their checks stay missing until
  approved. The default workflow token is read-only.

## Never attach a self-hosted runner

The repository is **public** and these workflows run on pull requests, including pull requests from
forks. A self-hosted runner would run a stranger's code on that machine. Keep every `runs-on` on a
GitHub-hosted label. The self-hosted runner that spec 018 described is no longer used.

## When Xcode changes

Use only versions the chosen runner image lists (<https://github.com/actions/runner-images>).

- `verify.yml`: change `DEVELOPER_DIR`. For a new major Xcode, change `runs-on` too (the `xcode-27` label
  is tied to Xcode 27), and the label in `actionlint.yaml`.
- `codeql.yml`: change the `xcode-select` path, and the matrix `runner` of `c-cpp` and `swift` if that
  image does not list the version. Update the step name and comments that name Xcode 26.
- Update the versions written in this file and in `CLAUDE.md`.

CI's Xcode can differ from the one on a developer's Mac, so a result may differ between them.

## Checking locally

    ./Scripts/verify.sh
    actionlint
