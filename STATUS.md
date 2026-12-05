# Status
_Last saved: 2026-12-04 · Updated in every PR and by /project-format-toolkit:save-state._

## Where things stand
- Plugin is at v1.7.1 (PR #10): `scaffold.py sync` (and so `/project-format-toolkit:sync-rules`) refuses to run on the plugin's own repo and refuses to downgrade a project whose rules are newer than the installed plugin. The skill runs `sync --preflight` first and stops on `REFUSED`. The installed plugin on this machine is 1.7.0 (updated 2026-12-04); update again to get 1.7.1.
- v1.7.0 (PR #9): every PR now updates STATUS.md before it's opened, written as it will read after the merge. CI fails a PR that doesn't touch STATUS.md unless it has the `skip-status` label. `/save-state` on a clean main no longer opens a PR when STATUS.md is already current.
- v1.6.3 (PR #8) fixed guard false positives on `.env` text, made the guard track `git switch`/`checkout` through a command, and made scaffold.py write LF on Windows (which also fixed the false `DIFF .claude/settings.json` from sync).
- v1.6.1 and v1.6.2 (PRs #6, #7) fixed the /build CI-watch race and made the architect check new message text against existing messages.
- The selftest has 177 checks, all passing.

## Unfinished work
- none

## Next steps
1. Existing projects: run `/project-format-toolkit:sync-rules` to get the v1.7 rules and the v1.6.3 guard, then add the STATUS.md step and `labeled, unlabeled` PR types to `.github/workflows/ci.yml` by hand (ci.yml isn't synced; copy from `skills/project-starter/templates/github/workflows/ci.yml.tmpl`), and create the `skip-status` label (`gh label create skip-status`).
2. Add `.claude/settings.json` (Claude hooks for guard + session start, permissions, no attribution). Claude isn't allowed to write its own settings, so the user adds it. Until then the Claude guard doesn't run here, including for subagents' Bash.
3. Projects scaffolded before v1.2.0: also add the `no-commit-to-branch` hook, the CI PR-title step and the `setup-uv@v10.3.3` pin by hand.

## Open questions
- coder, test-writer and scribe have Bash, which frontmatter can't limit by path; only their prompts keep them to checks and read-only git. Is a guard hook rule for subagents worth adding?
- Should `sync-rules` also offer to patch the CI workflow (PR-title and STATUS.md steps), so step 1 above stops being manual?
