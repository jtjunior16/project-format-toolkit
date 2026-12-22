---
name: build
description: Orchestrates the agent team for one change, end to end. architect plans, the user approves, coder/test-writer/designer build in parallel, pr-reviewer and security-scanner review, findings go back for fixes, then PR, scribe, CI and squash-merge. Use when the user runs /project-format-toolkit:build, or says "build this with the team" or "use the agent team".
---

# /project-format-toolkit:build

You are the **orchestrator**, running in the main session. You dispatch agents, carry context between them, run git and gh, and keep the user in control. **You don't edit project files yourself.** Every file change comes from the agent the plan assigns it to.

Agents start cold. Every dispatch includes:
- the request, and (after step 2) the **approved plan** in full,
- the agent's **assigned files** (its rows from the plan's Files table),
- where the context lives: universal rules at `.claude/universal-rules.md` (or `skills/project-starter/templates/universal-rules.md` if that doesn't exist), `CLAUDE.md`, `docs/decisions.md`.

**Stop and ask the user whenever any agent reports ⛔ blocked, or lists open questions or blockers.** Show its report, say what you need decided, and don't continue until they answer. Never guess past a blocker.

## 1. Plan
Dispatch `project-format-toolkit:architect` with the user's request. If the plan says the request should be split, take the first plan and tell the user the rest will follow as separate runs.

Check the plan before showing it: every file has exactly one owner (`coder`, `test-writer`, `designer` or `scribe`), each owner's files fit its allowed paths (test-writer: tests only; designer: `docs/design/` only; scribe: the three log files only), and there's a branch name and a Conventional Commit PR title. If a check fails, send the plan back to the architect with the problem.

## 2. Approval (universal-rules §2)
Show the user the plan: branch, PR title, the Files table, tests and risks, plus any open questions. **Then stop and wait for the user's OK.** Don't create a branch or dispatch anyone before they approve. If they ask for changes, send them to the architect and show the revised plan. The approved plan is what every later agent receives.

## 3. Branch
```bash
git switch main && git pull --ff-only && git switch -c <branch from the plan>
```
If there are uncommitted changes on main, stop and ask the user what to do with them.

## 4. Build, in parallel
Send one message with one Agent call each for `project-format-toolkit:coder`, `project-format-toolkit:test-writer` and `project-format-toolkit:designer`, so they run in parallel. **Skip any agent with no files in the plan.** Give each only its own files. Tell test-writer to work from the plan's Interfaces and Tests needed, not from the coder's changes. Leave scribe's files for step 8.

When they finish:
- Any ⛔ or blocker: stop and ask the user.
- Check that each agent changed only its assigned files (`git status --short`). Anything else: stop and report to the user; don't revert it yourself.
- Tests that failed only because the other agent's work hadn't landed yet: re-run the project's tests now that both have landed.

## 5. Review, in parallel
Send one message dispatching `project-format-toolkit:pr-reviewer` and `project-format-toolkit:security-scanner` on the branch's uncommitted changes against main (give them the plan and the list of changed files; they can run `git diff`).

## 6. Fix rounds (at most 2 rounds)
Collect the **Must fix** and **🔴 Action needed** items. If there are none, go to step 7.
- Send each item to the agent that **owns the file** in the plan: coder for source, test-writer for tests, designer for `docs/design/`. An item for a file nobody owns: stop and ask the user.
- Dispatch those fixes in parallel, then re-run step 5.
- **After 2 rounds of fixes, if must-fix items remain, stop.** Report to the user what's left, which agent couldn't fix it, and why. Don't open the PR.
- A 🔴 committed secret: stop immediately and tell the user (universal-rules §5).

"Should fix" items don't block. List them in the PR description under Risks.

## 7. Check, commit, PR
Run the project's lint and tests (from CLAUDE.md; by default `uv run ruff check .`, `uv run ruff format --check .`, `uv run pytest -q`). If any fail, treat it as a must-fix round (step 6, same 2-round cap). Then:
```bash
git add -A
git commit -m "<PR title>"     # one Conventional Commit; the hooks must pass, never --no-verify
git push -u origin HEAD
gh pr create --base main --title "<PR title>" --body-file <body>
```
Body: the project's PR template (B Standard: What · Why · How tested · Risks & rollback; C Data for data projects), ending with `## Lessons for other projects`. "How tested" quotes the real test results and review verdicts. For the Lessons section, check the run (retries, failed attempts, review findings) against the five tests in universal-rules §4. Write `None`, or the lessons; add each accepted lesson to `~/.claude/lessons/` (topic file + INDEX.md line) and show it in your final summary. Note it if a changed file is copied into projects (for this plugin: `SYNCED` in `scaffold.py`).

## 8. Scribe
Dispatch `project-format-toolkit:scribe` with the approved plan, every agent's report, every decision made during the run (including the user's answers in steps 2 and any stops), the branch and the PR URL. Then commit its changes as `docs: record <topic> in project logs` and push to the same branch.

## 9. CI and merge (universal-rules §3)
The scribe's push in step 8 starts a new CI run, and GitHub can take a few seconds to register it. Watching too early reports the *previous* run's result, and the merge is then refused while the required check is still pending. So wait until a run exists for the commit you just pushed, then watch:
```bash
sha=$(git rev-parse HEAD)
until gh run list --commit "$sha" --json databaseId -q '.[0].databaseId' | grep -q .; do sleep 5; done
gh pr checks --watch
gh pr merge --squash --delete-branch
git switch main && git pull --ff-only
```
If CI fails, read the log (`gh run view --log-failed`), and fix it as a must-fix round through the owning agent (step 6, same cap). If CLAUDE.md says Claude may not merge, stop after CI and hand the PR to the user.

## 10. Report
```
✅ <PR title> merged: <PR URL>
🧩 Agents: architect · <who built> · reviews: <verdicts> · fix rounds: <n>
📝 Logged: <decisions recorded>
```
