# Status
_Last saved: 2026-12-18 20:29 · Updated in every PR and by /project-format-toolkit:save-state._

## Where things stand
- Plugin is at v1.8.0 (PR #11): private-repo mode. The interview asks repo visibility (default private) and records it in CLAUDE.md. project-starter creates the repo with `gh repo create --private` and skips branch protection for private repos (the free plan can't have it; the Claude hook and `no-commit-to-branch` guard main). Scaffolded STATUS.md notes the gap and the ~2,000 free CI minutes a month. `/start` checks protection only on public repos.
- The installed plugin on this machine is 1.8.0 (updated 2026-12-18), so `/project-format-toolkit:sync-rules` now refuses this repo instead of writing stale copies.
- v1.7.1 (PR #10): `scaffold.py sync` refuses the plugin's own repo and rule downgrades; the skill runs `sync --preflight` first. v1.7.0 (PR #9): every PR updates STATUS.md, and CI fails a PR that doesn't (unless labeled `skip-status`).
- The selftest has 185 checks, all passing.

## Unfinished work
- none

## Next steps
1. Existing projects: run `/project-format-toolkit:sync-rules` to get the v1.8 rules and the v1.6.3 guard, add the `Repo visibility:` line to CLAUDE.md (sync-rules offers it; without it the repo counts as private), then add the STATUS.md step and `labeled, unlabeled` PR types to `.github/workflows/ci.yml` by hand (ci.yml isn't synced; copy from `skills/project-starter/templates/github/workflows/ci.yml.tmpl`), and create the `skip-status` label (`gh label create skip-status`).
2. Add `.claude/settings.json` (Claude hooks for guard + session start, permissions, no attribution). Claude isn't allowed to write its own settings, so the user adds it. Until then the Claude guard doesn't run here, including for subagents' Bash.
3. Projects scaffolded before v1.2.0: also add the `no-commit-to-branch` hook, the CI PR-title step and the `setup-uv@v10.3.3` pin by hand.

## Open questions
- coder, test-writer and scribe have Bash, which frontmatter can't limit by path; only their prompts keep them to checks and read-only git. Is a guard hook rule for subagents worth adding?
- Should `sync-rules` also offer to patch the CI workflow (PR-title and STATUS.md steps), so step 1 above stops being manual?
