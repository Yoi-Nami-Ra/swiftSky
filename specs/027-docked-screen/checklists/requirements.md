# Specification Quality Checklist: The Docked Screen

**Purpose**: Validate specification completeness and quality before proceeding to planning
**Created**: 2026-12-14
**Feature**: [spec.md](../spec.md)

## Content Quality

- [x] No implementation details (languages, frameworks, APIs)
- [x] Focused on user value and business needs
- [x] Written for non-technical stakeholders
- [x] All mandatory sections completed

## Requirement Completeness

- [x] No [NEEDS CLARIFICATION] markers remain
- [x] Requirements are testable and unambiguous
- [x] Success criteria are measurable
- [x] Success criteria are technology-agnostic (no implementation details)
- [x] All acceptance scenarios are defined
- [x] Edge cases are identified
- [x] Scope is clearly bounded
- [x] Dependencies and assumptions identified

## Feature Readiness

- [x] All functional requirements have clear acceptance criteria
- [x] User scenarios cover primary flows
- [x] Feature meets measurable outcomes defined in Success Criteria
- [x] No implementation details leak into specification

## Notes

- All items pass. The two [NEEDS CLARIFICATION] markers the first pass left open — FR-001's presentation
  shape and FR-006's Trade behaviour until specs/028 lands — were settled by the user on 2026-12-14,
  taking the suggested answers: FR-001 is an opaque full-scene screen covering the surface, and FR-006
  keeps Trade present and enabled, its press posting the open-market intent that becomes the market's
  opening handshake when specs/028 lands. Both are resolved in the spec's Clarifications section (as
  user-decided answers, not assumptions) and in the FRs' wording; no marker remains.
- The clarify-auto pass of 2026-12-14 added three more Clarifications entries, all marked as assumptions
  with their evidence: assistive focus moves to the screen's title on appearance (constitution Principle
  IV; the platform's full-screen-appearance convention), the element order is illustrative not mandated
  (no design exists; the POC is a starting point), and a user-driven Dynamic Type change may relayout
  once transiently over budget (SKY-91's measured 28–39 ms) while schedule-driven relayouts stay
  forbidden. No checklist item changed state; all still pass.
- The speckit-analyze pass of 2026-12-14 (two remediation rounds, read-only analysis plus
  pre-authorized fixes to this directory's artifacts) tightened: FR-005 and the undock-intent
  entity now name `leave` (specs/025 FR-010's case) explicitly; FR-006 and the snapshot entity
  now state the station-only Trade rule and the body-kind field the Clarifications decided; the
  Trade enumerations in Stories 1, 3 and 4 and SC-002 carry their station qualifier; and tasks
  T013/T020/T024/T009/T010 were aligned with the contracts and quickstart (checks 8, 16, 17 and
  FR-009 now explicitly covered). All items still pass; no marker regressed.
- Technology names (SwiftUI, Metal, `SurfaceEvent`, `Sources/SwiftSkyPlatform/Screens/`, the
  `--debug-docked` launch argument) appear as references to decided or shipped work — SKY-89/SKY-90's
  decided UI approach, 001 FR-007a's amendment, SKY-92's channel, SKY-15's string-catalog rule, the
  `--debug-world-grid` precedent — not as new implementation choices made by this spec. The spec's own
  decisions (the visibility rule, the intents, the cost budgets) are stated as behaviour.
- SKY-95's "keeps running" resolution and SKY-91's cost findings are written as binding assumptions, not
  questions, as the ticket instructs.
- SC-003 names the frame summaries' fields (`mainworst`, `allocs`) because they are the project's
  established, instrumented-build measurement surface (011, 012), the same precedent spec 023's SC-003
  follows; the outcomes they measure (main-thread cost, allocation count) are user-facing quality, not
  implementation detail.
