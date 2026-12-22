# Journal
_Newest first. Short entries as work happens: what was done, what was learned, what surprised us._

## 2026-12-22
- Added cross-project lessons (v1.9.0, `feat/cross-project-lessons`). A plugin SessionStart hook prints `~/.claude/lessons/INDEX.md` into every session; PR templates B and C and this repo's template gain `## Lessons for other projects`; CI fails a PR without it (`skip-lessons` label to skip); universal-rules §3/§4 add the five tests and pruning. Created the store on this machine with 7 seed lessons from chess_training.
- Found while planning: the brief assumed a 1.7 → 1.8 bump, but 1.8.0 had already shipped, so this is 1.9.0. save-state opened PRs with `gh pr create --fill`, whose body would have failed the new gate; it now passes an explicit body.
- Plugin hooks are declared in `hooks/hooks.json` at the plugin root and use `${CLAUDE_PLUGIN_ROOT}`; confirmed against installed official plugins before building.
- Selftest 206 passed, 0 failed (21 new checks). Lessons from this PR: none passed the five tests.

## 2026-12-18
- Added private-repo mode (v1.8.0, `feat/private-repo-mode`). The interview asks the repo's visibility (default private), and CLAUDE.md records it. project-starter creates the repo with `gh repo create --private` and skips branch protection on private repos instead of letting it fail with a 403. Scaffolded STATUS.md notes the gap once, plus the ~2,000 free CI minutes a month. `/start` now checks branch protection on public repos and shows `n/a (private)` on private ones.
- Found while planning: `/start` never checked branch protection, so "don't flag it for private repos" meant adding the check for public repos first. There's no changelog file: the journal and decisions log serve that purpose.
- Selftest 185 passed, 0 failed (8 new checks).
- `/project-format-toolkit:sync-rules` was invoked in this repo with the installed plugin still at 1.7.0, which predates the refusal checks. Not run: it would have written v1.7 copies over the v1.8 rules. Updated the installed plugin from 1.7.0 to 1.8.0 (marketplace update, plugin update, `/reload-plugins`), so the script now refuses this repo itself.

## 2026-12-04
- `/project-format-toolkit:sync-rules` was run in the plugin's own repo with the installed plugin at 1.5.0. It would have created stale copies of the templates here and downgraded the rules from v1.7 to v1.5, and nothing stopped it. Now `scaffold.py sync` refuses both cases before writing anything, and the skill starts with `sync --preflight` (v1.7.1, `fix/sync-rules-refuse-unsafe-targets`). Putting the checks in the script means they hold even if the skill's steps are skipped. Also updated the installed plugin from 1.5.0 to 1.7.0.
- STATUS.md is now updated in every PR (v1.7.0, `feat/status-in-every-pr`). PR #8 shipped without a STATUS update because the rules only required one at shutdown, which would have left a save-state PR whose only job was refreshing STATUS.md. CI now fails a PR that doesn't touch STATUS.md (`skip-status` label to skip), pr-reviewer checks STATUS describes the post-merge state, and `/save-state` on a clean main skips the PR when STATUS is current. This PR is the first to follow the rule; its STATUS.md also replaces the one still describing PR #5.
- Fixed four bugs hit while scaffolding a project on Windows (v1.6.3, `fix/guard-false-positives-and-crlf`). The guard blocked commands that only mention `.env` as text (a sed replacement, `git check-ignore -q .env`, a heredoc PR body), and checked the branch once per command, so `git switch -c x && git commit` on main was blocked while `git switch main && git commit` from a branch got through. scaffold.py wrote CRLF files on Windows, which made `sync` report a false `DIFF .claude/settings.json`.
- The guard now splits commands into segments, masks quoted text, comments and heredoc bodies unless an interpreter runs them, and tracks the branch through `git switch`/`git checkout`. Every new selftest check fails on the old code. Selftest 162 passed, 0 failed.
- Surprised us: inside the selftest, Git Bash's `grep` for a carriage-return byte matched every file, so CR checks run through Python. Also, the template renderer read an f-string's `{{commit}}` in guard.py as a placeholder.
- The architect now checks new user-visible text against existing messages and gives tests a unique match pattern (v1.6.2, `fix/architect-check-message-overlap`), the second lesson from the first /build run.
- Fixed a race in /build step 9 (v1.6.1, `fix/build-ci-watch-race`): it now waits for a CI run on the just-pushed commit before watching checks. Found in the first /build run, where branch protection refused a merge that the stale watch had cleared.
- Updated the installed plugin from 1.2.0 to 1.5.0 (`claude plugin marketplace update jt-plugins`, then `claude plugin update project-format-toolkit@jt-plugins`, then reload), and used it for the first real `/project-format-toolkit:build` run: the stale-STATUS warning (v1.6.0, branch `feat/stale-status-warning`, PR #5).
- What worked: the stop for plan approval; coder and test-writer working in parallel on one branch with no file conflicts; the tests, written from the plan and not the code, caught a phrase clash.
- Lesson: the architect's interface told the tests to match "STATUS.md was last saved", which the existing commits-since warning also contains. Architect plans should check new message text against existing messages.
- pr-reviewer and security-scanner each independently found that the `date | None` annotation would crash the hook on Python 3.9 or older. Fixed in round 1 with `from __future__ import annotations`. Selftest 128 passed, 0 failed.
- Left as noted risks in the PR: the silent `except Exception` is deliberate, and there is no test for non-UTF-8 bytes in STATUS.md.
- Added the `/project-format-toolkit:build` orchestrator skill (v1.5.0), the last PR of the agent-team revamp. All three PRs (#2, #3, this one) went branch → PR → squash-merge per §2–3.
- The selftest now checks that every `project-format-toolkit:<name>` reference resolves to a real agent or skill, and that /build keeps its approval stop, blocker stop and 2-round cap.
- Added the designer and scribe agents (v1.4.0), PR 2 of the agent-team revamp. Next: the `/build` orchestrator skill.
- The selftest now checks that the scribe and save-state document the same STATUS.md headings and decision fields, including a drift case.
- Added the architect, coder and test-writer agents (v1.3.0), the first PR of the agent-team revamp. Next: designer and scribe, then the `/build` orchestrator skill.
- Surprised us: the docs say subagents can spawn subagents (up to 3 levels), contrary to the plan's assumption. We kept the orchestrator as a skill anyway (see decisions).
- Found and fixed this: pr-reviewer, security-scanner, `/toolkit` and `/start` only looked for `.claude/universal-rules.md`, so in this repo they missed the rules entirely.
- The selftest now checks every agent's frontmatter (name matches the file, description, tools, a known model, no Agent tool) and that agents with Write/Edit list their allowed paths, including negative cases.

## 2026-11-06
- Switched the conventions to branch → PR → squash-merge (v1.2.0). This change is the first to follow them, on `feat/branch-pr-workflow`.
- Learned: pre-commit's `no-commit-to-branch` would block a new repo's very first commit, so project-starter now makes that commit before installing the git hooks. The Claude guard allows it by checking for an empty HEAD and a missing `origin/main`.
- Learned: the selftest's placeholder check matched GitHub's `${{ … }}` expressions. It now only looks for the kit's `{{UPPER_CASE}}` placeholders.
- Pinned astral-sh/setup-uv to v10.3.3 (v1.1.1). The template's `@v10` doesn't exist, so CI broke in every scaffolded project.
- The repo now follows its own rules: CLAUDE.md, `.claude/settings.json`, pre-commit, CI, STATUS.md and these logs.
- Added `.venv` creation to project-starter and a `.venv` check to session start / start session (v1.1.0).
- Found and fixed this: `session_start.py` crashed on Windows consoles (cp1252 can't encode its emoji), so the hook never showed its warnings there.
- Found and fixed this: the selftest needs a working Python, and Git Bash on Windows often has none. It now falls back to uv. It also checks that `plugin.json` and the universal-rules version agree.
