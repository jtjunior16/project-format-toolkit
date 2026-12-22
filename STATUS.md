# Status
_Last saved: 2026-12-22 · Updated in every PR and by /project-format-toolkit:save-state._

## Where things stand
- Plugin is at v1.9.0 (PR #13): cross-project lessons. A plugin SessionStart hook (`hooks/hooks.json`) prints `~/.claude/lessons/INDEX.md` into every session where the plugin is enabled (first 60 lines, silent if missing). Every PR body ends with `## Lessons for other projects`; CI fails a PR without it unless labeled `skip-lessons`. universal-rules §4 holds the five tests, the entry format and pruning.
- The lessons store exists on this machine with 7 seed lessons from chess_training (windows, local-web-apps, testing, docker-postgres).
- v1.8.0 (PR #11): private-repo mode, private by default. v1.7.x: every PR updates STATUS.md (CI-checked); `sync` refuses the plugin's own repo and downgrades.
- The selftest has 206 checks, all passing.

## Unfinished work
- none

## Next steps
1. Update the installed plugin on this machine to 1.9.0 (marketplace update, plugin update, `/reload-plugins`). Until then the lessons hook doesn't run here.
2. Create the `skip-lessons` label in this repo: `gh label create skip-lessons`.
3. Existing projects: run `/project-format-toolkit:sync-rules` (copies `check_pr_body.py`, shows the new lessons permissions in settings.json), then make the manual changes in its steps 8–10: the STATUS.md and Lessons CI steps in `.github/workflows/ci.yml`, the Lessons section in `.github/pull_request_template.md`, the `Repo visibility:` line in CLAUDE.md, and the `skip-status` and `skip-lessons` labels.
4. Add `.claude/settings.json` (Claude hooks for guard + session start, permissions, no attribution). Claude isn't allowed to write its own settings, so the user adds it. Until then the Claude guard doesn't run here, including for subagents' Bash.

## Open questions
- coder, test-writer and scribe have Bash, which frontmatter can't limit by path; only their prompts keep them to checks and read-only git. Is a guard hook rule for subagents worth adding?
- Should `sync-rules` also offer to patch the CI workflow and PR template, so step 3 above stops being manual?
