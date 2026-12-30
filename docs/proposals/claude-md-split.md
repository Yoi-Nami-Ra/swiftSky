# Proposal: split CLAUDE.md into always-on rules and docs/

Date: 2026-12-30. Status: proposal for review, not a decision.

## Problem

`CLAUDE.md` is 522 lines / 47,502 characters (~12k tokens) and is loaded in
full in every session. Breakdown on current `main`:

| Section | Characters | Character |
|---|---|---|
| What this repository is | 11,278 | mostly spec history |
| Language (IMPORTANT) | 462 | always-on rule |
| The Spec-Driven Development workflow | 1,454 | always-on rule + command list |
| Feature numbering (IMPORTANT) | 532 | always-on rule |
| Scripts | 939 | tooling description, needed for SDD |
| Templates | 265 | description, needed for SDD |
| Key locations | 32,455 | detailed file and behaviour description |

An always-on rule hidden in a document opened on demand disappears on tasks
that never open it, while a single-task procedure works just as well from an
on-demand document as from `CLAUDE.md`. Conclusion, the reverse of the current
state: only always-on rules and one-line pointers stay in `CLAUDE.md`;
description and history move to `docs/`.

## Stays in CLAUDE.md (budget: ~120 lines / ~10,000 characters)

The current file averages about 90 characters a line, so 120 lines is about
10,000 characters, not 6,000. That is the budget, with the Language and
manual-test rules included.

1. What the repository is, in five sentences: an iOS/macOS game, Swift + Metal,
   SwiftUI only for the management screens in
   `Sources/SwiftSkyPlatform/Screens/`, HUD and world in Metal, three layers,
   a public repository, machine-specific notes in `CLAUDE.local.md`.
2. Language: everything written for this project is in English — documents,
   specs and tickets, code comments and log messages, branch names, commit
   messages, and pull request titles, descriptions, reviews and comments —
   whatever language the conversation is in; localization files are the
   exception. This section stays inline, in full.
3. The constitution: the five principles in one paragraph plus a pointer to
   `.specify/memory/constitution.md` (version, bump + Sync Impact Report).
4. `./Scripts/verify.sh` — the only verification command; a plain
   `swift build` is not enough.
5. The instrumented build in three sentences: measurements only from it,
   Release without instrumentation, details in `docs/`.
6. SDD: the phase order and the human-review gates in one list; details in
   the speckit skills.
7. Feature numbering: always check remote branches first (command inline).
8. Merge and CI rules: merge only with green checks for the current head;
   ticket statuses on `main` only `idea`/`refine`/`ready`/`dropped`/`done`;
   never a self-hosted runner (public repository); macOS code compiles under
   both Xcode 26.5 and Xcode 27; pushing and GitHub settings only with the
   developer's explicit go-ahead.
9. Manual tests: a pull request needing testing by hand carries the permanent
   `manual-test` label and a **Manual tests** checklist in its description;
   the tester ticks the checklist and adds `manual-test-passed`; a later push
   removes `manual-test-passed` and unticks what must be tested again; never
   merge a `manual-test` pull request without `manual-test-passed`, even with
   green checks.
10. The rules pulled out of "Key locations" (next section), one line each.
11. A "Read before touching X" section: one-line pointers to the documents
    below, phrased as instructions, not suggestions.

## Rules to pull out of "Key locations" before the move

Some always-on rules live inside "Key locations" and would move to `docs/`
with it, against this proposal's own "no critical rule lives only in docs".
They are copied into the always-on list above (item 10) before the move; the
detailed text stays with the file description in `docs/`:

- Platform tests must never create a Metal device; `verify.sh` enforces this.
- Every user-facing string goes through `UserFacingText` and
  `Resources/Localizable.xcstrings`: a catalog key and a member there, no
  `defaultValue`, looked up with `bundle: .module`; the rendering layer holds
  no user-facing wording; debug-overlay text stays out.
- Anything drawn from the ship's pose uses the `shipPose` argument to
  `Renderer.render(state:shipPose:…)`, never `state.ship`, so it never drifts
  from the sprite.
- `design/` is the source of truth for bundled images: the copies under
  `Sources/…/Resources/` are byte-identical, `verify.sh` fails if they
  differ, so copy the design file over the bundled one.
- The CI, merge and manual-test rules of items 8–9, which today sit inside
  the `.github/workflows/` entry of "Key locations".

The move pull request lists every rule it pulls out this way, so the list can
be checked against "Key locations" before merging.

## Moves to docs/ (content unchanged, only relocated)

- `docs/built-so-far.md` — the whole spec history from "What this repository
  is", moved whole: a shortened copy in `CLAUDE.md` would drift. Updated with
  one line when a spec merges, as `CLAUDE.md` is today.
- `docs/key-locations/` — the whole "Key locations" section (32k characters:
  layer file descriptions, allocation counter, debug arguments, probes, CI
  detail), split into one file per layer (simulation, rendering, platform,
  plus tests/CI/tooling), so "read before touching X" loads one layer's file,
  not all 32,000 characters.
- `docs/speckit-scripts.md` — Scripts + Templates; the speckit skills call
  those scripts themselves.

Pointer examples in `CLAUDE.md`:

- "Before changing simulation code, read `docs/key-locations/simulation.md`."
- "Before adding a spec, read `docs/built-so-far.md` for what already exists."
- "Frame-time and allocation measurements: `docs/key-locations/platform.md`,
  allocation counter."

## Not touched

- The speckit skills (`.claude/skills/speckit-*/`) — already on-demand
  procedures.
- The constitution and the specs — sources of truth, unchanged.
- No critical rule ends up only in `docs/`: the invariants (layers, language,
  verify, merge, manual tests, tickets, runner, numbering, and the pulled-out
  rules above) stay inline in `CLAUDE.md`.

## Risks and mitigations

1. A session does not open `docs/` before editing a file described there.
   Mitigation: pointers as instructions per area plus the invariants inline;
   the file description is in the code and the spec anyway — `docs/` is a
   shortcut, not the only source.
2. `docs/` drifts from the code. Mitigation: the same discipline as today
   (update when a spec merges), only in another file; `verify.sh` unchanged.
3. The move itself drops or alters text. Mitigation: one pull request, a pure
   text move verified paragraph by paragraph against the old file, with the
   pulled-out rules listed separately; no content changes beyond the pointers
   and the pulled-out rule lines.

## Order

1. Review of this proposal.
2. Once agreed: one move pull request — the new `CLAUDE.md` plus `docs/`,
   diff verified as a relocation (paragraph comparison before/after).
3. Merge only after green checks for the current head and approval, as usual.

## Settled in review

1. Scripts + Templates move to `docs/speckit-scripts.md`.
2. "Built so far" moves whole; no shortened copy in `CLAUDE.md`.
3. Budget: about 120 lines and 10,000 characters.
4. `docs/key-locations/` is split one file per layer.
