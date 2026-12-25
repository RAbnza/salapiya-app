# Salapiya: Working Rules

## Source of truth
- Read the relevant docs before changing code. The README documentation index lists them:
  - Product and features: docs/PRODUCT_AND_FEATURES.md
  - Architecture: docs/ARCHITECTURE.md
  - Database: docs/DATABASE.md
  - Domain rules: docs/DOMAIN_RULES.md
  - Design system: docs/DESIGN_SYSTEM.md
  - Operations and release: docs/OPERATIONS_AND_RELEASE.md
  - Development history: docs/DEVELOPMENT_HISTORY.md
  - Architecture decision records: docs/adr/
- The 0.8 plan is archived at docs/archive/UPDATE_0.8_PLAN.md: the record of how 0.8's rules and designs were reached, with each milestone's "As built". The frontend audit behind it is docs-frontend-audit.md at the repo root, a local file not in git.
- The 0.9 plan is archived at docs/archive/UPDATE_0.9_PLAN.md: the record of how 0.9's rules and designs were reached, with each milestone's "As built".
- The 1.0 plan is archived at docs/archive/UPDATE_1.0_PLAN.md: the record of how 1.0's guided tours were reached, with each milestone's "As built". No version after 1.0 is planned yet; iOS and Mac wait there with none picked.
- docs/archive/ holds superseded handoffs, plans, and the pre-redesign design system. Treat it as historical, not as a rule source.
- Code and documented decisions beat assumptions. If a request conflicts with a documented rule, keep the rule and flag the conflict.

## Writing docs
- Every new or updated doc (docs/, README, ADRs, GitHub release notes) reads like my own dev notes, the way all the docs were rewritten on 2026-11-03. Use the current docs as the reference for tone.
- First person ("I built…", "I approved…"), plain words, short paragraphs. Imperative steps are fine in runbooks.
- Don't write it like an AI report:
  - no "Chat N" or session numbers; name milestones and stages by what they build;
  - no "the user", "the owner" or "the maintainer" when it means me;
  - no agent wording such as "assignment", "authorized", "claimed" or "stop before";
  - no filler, hype or recap paragraphs.
- Keep facts exact when wording changes: numbers, dates, versions, names, code, links and rules. Keep tables and code blocks for data and commands, and keep headings stable so links don't break.

## Testing
- Run ONLY targeted tests for the feature being changed. For UI work: `flutter analyze` on changed paths plus targeted widget tests.
- Never run the full unit/integration/e2e suite, a full build, or a broad quality pipeline unless I ask.
- Never claim a test passed unless it actually ran and passed. Report environment blockers honestly.
- You cannot see the running app: end UI work with a short list of manual checks for me (screen, platform, what to look at).

## Scope and safety
- Do only the stage named in my message. Do not start the next stage.
- Keep changes minimal. No unrelated refactors, entities, screens, or docs.
- Update user-facing documentation in place in the relevant major doc. Do not add new standalone doc files unless I ask.
- Migrations must be non-destructive. Preserve profile isolation and offline-first behavior.
- No new dependencies unless unavoidable (see the UI package rule below).
- Leave unrelated working-tree changes untouched. Stage files explicitly; never `git add -A`.
- Do not commit until I approve the diff.
- Never commit secrets, local databases, or user data.
- Never push, force-push, or rewrite history without my explicit approval.

## UI rules
- docs/DESIGN_SYSTEM.md is the source of truth for UI design. Follow it. When I approve or reject a design decision, record it in its decision log.
- Theme tokens only: no hard-coded colors, spacing, radii, or font sizes in widgets (consistency_sweep_test checks real-use code).
- User-facing wording follows the glossary in docs/DESIGN_SYSTEM.md §7: Salapiya tracks money activity that happens elsewhere; it never lends, borrows, or pays. Change user-facing strings only, never class, field, table, or route names.
- Brand: the Salapiya logo and name stay; purple stays the brand accent.
- Android and Windows share components; layouts may adapt per platform. Every component supports light, dark and high contrast.
- UI packages (charts, windowing, fonts, icons) are allowed when they are offline-capable, maintained, and their assets are bundled locally. State why each is needed before adding it.

## Reporting
- Keep one running handoff Markdown file (docs-handoff.md at the repo root). Update that same file every time something changes, across tasks and for the whole session. Start a new handoff file only when I explicitly say so; otherwise assume the existing one is still the active file.
- The handoff is a summary, not full detail: short entries on what changed, status, open items, "Needs approval" items, and blockers. Rewrite or trim stale entries so the file stays short. No extra summary or status files.
- Keep handoff files untracked: do not `git add` or commit them unless I ask.
- Keep chat replies short; put detail in the handoff file.

## Commits
- Do not add yourself (or any AI) as a co-author on commits.
