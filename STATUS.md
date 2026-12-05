# Status
_Last saved: 2026-12-04 · Overwritten by /project-format-toolkit:save-state at the end of each session._

## Where things stand
- Plugin is at v1.6.0 once PR #5 merges (main is v1.5.0 until then). The session-start hook now warns when STATUS.md is more than 7 days old, using its `_Last saved:` line, then the last git commit to it.
- `/project-format-toolkit:build` has now run once end to end (plan, approval, parallel build, review, fix round, PR, scribe) and worked as designed.
- The agent team: architect (read-only), coder, test-writer, designer, scribe (each writes only its assigned paths), pr-reviewer and security-scanner (read-only).
- The selftest has 128 checks, all passing, covering agent frontmatter, least privilege, scribe/save-state format agreement, /build's safety stops and the new stale warning.

## Unfinished work
- PR #5 (https://github.com/jtjunior16/project-format-toolkit/pull/5), branch `feat/stale-status-warning`: awaiting CI and squash-merge. Nothing else is left on it.

## Next steps
1. After PR #5 merges: `git switch main && git pull --ff-only`.
2. Tune the architect prompt so plans check new message text against existing messages (the stale warning's test phrase clashed with the commits-since warning).
3. Add `.claude/settings.json` (Claude hooks for guard + session start, permissions, no attribution). Claude isn't allowed to write its own settings, so the user adds it. Until then the Claude guard doesn't run here, including for subagents' Bash.
4. Projects scaffolded before v1.2.0: run `/project-format-toolkit:sync-rules`, and add the `no-commit-to-branch` hook, the CI PR-title step and the `setup-uv@v10.3.3` pin by hand.

## Open questions
- coder, test-writer and scribe have Bash, which frontmatter can't limit by path; only their prompts keep them to checks and read-only git. Is a guard hook rule for subagents worth adding?
- Commits made in GitHub's web editor go straight to main unless they're made through a PR. Branch protection now requires a PR, so the web editor offers "create a new branch" instead.
