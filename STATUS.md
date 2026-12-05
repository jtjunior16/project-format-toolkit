# Status
_Last saved: 2026-12-04 · Overwritten by /project-format-toolkit:save-state at the end of each session._

## Where things stand
- Plugin at v1.5.0 with an agent team: architect (plans, read-only), coder, test-writer, designer, scribe (each writes only its assigned paths), pr-reviewer and security-scanner (read-only).
- `/project-format-toolkit:build` orchestrates them for one change: plan → user's OK → parallel build → review with at most 2 fix rounds → PR → scribe → CI → squash-merge. It stops and asks on any blocker.
- Agents and `/toolkit`/`/start` find the rules in `.claude/universal-rules.md` or, in this repo, the live template.
- The selftest checks agent frontmatter, least privilege (allowed paths for writers, no Agent tool), scribe/save-state format agreement, and /build's safety stops.

## Unfinished work
none

## Next steps
1. Try `/project-format-toolkit:build` on a small real change in this repo or a scaffolded project, and tune the agent prompts from what happens.
2. Add `.claude/settings.json` (Claude hooks for guard + session start, permissions, no attribution). Claude isn't allowed to write its own settings, so the user adds it. Until then the Claude guard doesn't run here, including for subagents' Bash.
3. Projects scaffolded before v1.2.0: run `/project-format-toolkit:sync-rules`, and add the `no-commit-to-branch` hook, the CI PR-title step and the `setup-uv@v10.3.3` pin by hand.

## Open questions
- coder, test-writer and scribe have Bash, which frontmatter can't limit by path; only their prompts keep them to checks and read-only git. Is a guard hook rule for subagents worth adding?
- Commits made in GitHub's web editor go straight to main unless they're made through a PR. Branch protection now requires a PR, so the web editor offers "create a new branch" instead.
