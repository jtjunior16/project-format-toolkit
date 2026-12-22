# Decisions
_Newest first. One entry per decision: what was asked, what we chose, why. Never edit old entries. Add a new one that supersedes them._

## 2026-12-22: Cross-project lessons live in ~/.claude/lessons/, are captured at the PR step, and load through a plugin hook
Asked: Claude starts each session blank and auto-memory is per project, so a hard-won fix in one project is lost in the next. How should lessons reach every future project? (Design settled in a chess_training session; four details settled here.)
Chose:
- Store: `~/.claude/lessons/`, one Markdown file per topic plus `INDEX.md` (one line per lesson). Entries carry a date and source project and read "When X, do Y, because Z."
- Load: a plugin-level SessionStart hook (`hooks/hooks.json` → `hooks/lessons_index.py`), not the copied per-project `session_start.py`, so it runs in every project where the plugin is enabled. Silent when the index is missing. Not also imported from `~/.claude/CLAUDE.md`, which would load it twice.
- Size limit: the hook shows the first 60 index lines and warns past that, and §4 says to merge lessons to stay under it.
- Capture: at the PR step, not in /save-state. universal-rules §3/§4 (v1.9) add a `## Lessons for other projects` section to both PR templates, the five tests, and pruning in place. Claude writes accepted lessons and shows them in its summary without asking.
- Gate: `scripts/check_pr_body.py` (synced) fails a PR whose body lacks the section or leaves it empty; the CI step is skipped by a separate `skip-lessons` label. CI can't write to the home folder, so the content stays judgment (pr-reviewer checks it).
- save-state's `gh pr create --fill` calls now pass an explicit body with the section, or they would fail the gate. Minor bump to 1.9.0; sync-rules step 10 lists the manual changes for existing projects.
Why: the plugin is the one thing loaded in every project, so it should carry the lessons; the user's home folder is the only place shared by all projects without leaking into any repo. Work now ends at each PR, so that is where the question gets asked. A checker script is testable in the selftest, unlike inline shell. A separate label keeps skipping one gate from skipping the other. Alternatives that lost: capture in /save-state (rarely run now); CLAUDE.md import (double load, no silence when missing, no size cap); reusing `skip-status`.

## 2026-12-18: Repo visibility is a project-specific setting, private by default
Asked: Add a private-repo mode. Private repos on GitHub's free plan can't use branch protection, so the protection step fails with a 403.
Chose:
- universal-rules §2 (v1.8): `Repo visibility: public | private (default: private)`, a project-specific line recorded in CLAUDE.md. In a private repo, main is guarded by the Claude hook and `no-commit-to-branch` only.
- project-starter asks visibility in the interview, passes `--visibility` to scaffold.py, creates the repo with that visibility, and **skips** the protection step for private repos instead of trying it. scaffold.py writes the gap and the ~2,000 CI-minutes note into STATUS.md's open questions, so it's recorded once, in the first commit, with no follow-up `docs/` PR.
- `/start` checks protection only on public repos. A missing visibility line means private. Minor bump to 1.8.0.
Why: most new projects are private (client or business work), and a step that's known to fail adds noise and a "note the gap through a docs/ PR" chore. Defaulting to private is the safer mistake: a repo wrongly marked private only loses a check, while one wrongly marked public would leak code. Treating a missing line as private means existing projects don't get false warnings after updating the plugin. Alternative that lost: try protection and handle the 403 (wasted a step, and the outcome is predictable from visibility).

## 2026-12-04: Every PR updates STATUS.md, and CI enforces it (supersedes the shutdown-only STATUS rule)
Asked: Why isn't STATUS.md updated before each PR? A "save state" PR that only refreshes STATUS.md is bloat. Can STATUS be updated as part of every PR?
Chose:
- universal-rules §3/§4 (v1.7): every PR overwrites STATUS.md on its branch before `gh pr create`, written as it will read after the merge. `/save-state` rewrites it only if something changed since the last PR, and never opens a `docs/save-state-<date>` PR when nothing did.
- A CI step on PRs (plugin and scaffolded ci.yml) fails when the PR diff doesn't touch STATUS.md. The `skip-status` label skips it; `labeled`/`unlabeled` re-run CI.
- pr-reviewer checks the content (post-merge wording, no stale next steps). The status line now reads "Updated in every PR and by /project-format-toolkit:save-state". Minor bump to 1.7.0.
Why: the old rule tied STATUS to shutdown, so hand-run PRs (like #8) skipped it, and main's STATUS drifted until a separate save-state PR. A judgment-only rule is what failed on #8, so a gate backs it. Writing STATUS as post-merge avoids a follow-up PR to flip "awaiting CI" to "merged". The cost is that tiny PRs must touch STATUS too, which the label covers. Alternatives that lost: judgment only (already failed once); having save-state commit straight to main (breaks §2 and branch protection).

## 2026-12-04: The guard treats quoted text and heredoc bodies as data, unless an interpreter runs them
Asked: The guard blocked any command containing a `.env` token, including commit messages, sed replacement text and heredoc PR bodies. How narrow should the .env check be, and how should it be tested?
Chose: scan each command segment, skipping quoted strings, comments and heredoc bodies. Still scan them when the command is an interpreter (python, bash, sh, node, pwsh, powershell, perl, ruby, eval, ssh, also behind `uv run`, `env`, `sudo`, `xargs`), when a string follows `-c`/`-Command`, when a quoted string is a bare .env path, and when it contains command substitution. `git check-ignore`/`status`/`ls-files` are allowed unless piped or redirected. Tests went into `tests/selftest.sh`, not a new pytest suite. Patch bump to 1.6.3.
Why: treating all quoted text as data (not only text passed to echo/printf/gh/git commit -m) also covers sed scripts and grep patterns, and the interpreter and substitution exceptions keep the real reads blocked. A quoted bare path like `grep ".env" .gitignore` is still blocked, which errs on the safe side. The selftest already drives guard.py through stdin and is the only test suite CI runs.

## 2026-12-04: The architect checks new message text against existing messages
Asked: In the first /build run, the architect's plan told tests to match "STATUS.md was last saved", which the existing commits-since warning also contains. How do we stop plans from specifying ambiguous strings?
Chose: a planning rule in `agents/architect.md`: for any new user-visible text, Grep the existing messages in the same output, pick wording and a test pattern unique to the new message, and state both (plus any message it could be confused with) under Interfaces. The selftest checks the rule stays. Patch bump to 1.6.2; universal-rules unchanged.
Why: test-writer works from the plan, not the code, so an ambiguous pattern in the plan becomes a flaky or wrong test. Catching it at planning time is cheaper than a fix round, and this run only recovered because test-writer noticed on its own.

## 2026-12-04: /build waits for the new CI run before watching it
Asked: In the first /build run, `gh pr checks --watch` right after the scribe's push reported the previous run's pass, and the merge was refused because the required check was still pending. How should step 9 wait?
Chose: record `git rev-parse HEAD`, poll `gh run list --commit <sha>` every 5 seconds until a run exists, then `gh pr checks --watch`. Patch bump to 1.6.1; universal-rules is unchanged, so its v1.6 line stays.
Why: `gh pr checks` has no way to name the commit it should wait for, and `gh run list --commit` does. A fixed sleep would either waste time or still race. Branch protection already prevented a bad merge; this stops the false "CI passed" and the failed merge attempt.

## 2026-12-04: STATUS.md's age comes from its `_Last saved:` line, then git, never file mtime
Asked: How is STATUS.md's age measured for the stale warning?
Chose: the date in the first `_Last saved: YYYY-MM-DD` line (a trailing time is fine); if absent, the date of the last git commit that touched STATUS.md. File modification time is never used.
Why: the line is what save-state and the scribe write, and it survives clones. Git covers files without the line. mtime resets on clone or checkout, so it would give false results.

## 2026-12-04: No date found means no stale warning
Asked: What if neither the `_Last saved:` line nor git history gives a date?
Chose: skip the age warning silently.
Why: the hook only warns and never blocks, a missing STATUS.md already has its own warning, and a false "stale" is worse than no warning.

## 2026-12-04: The 7-day limit is a constant, not a setting
Asked: Should the stale threshold be configurable?
Chose: a `STALE_DAYS` constant in `session_start.py`.
Why: `session_start.py` is a SYNCED file that projects must not edit, and this repo has no config.yaml. Add a setting later if someone asks.

## 2026-12-04: Stale means strictly more than 7 days; future dates never warn
Asked: Where exactly is the cutoff, and what about dates ahead of today?
Chose: warn only when age is greater than 7 days. A date in the future never warns.
Why: this matches "more than 7 days", and clock skew between machines shouldn't trigger a warning.

## 2026-12-04: Fixed the reviewers' Python 3.10 should-fix inside this PR
Asked: pr-reviewer and security-scanner both flagged the `date | None` annotation, which crashes on Python 3.9 and older. Should-fix items don't block, so fix it here or leave it?
Chose: fix it in PR #5 by adding `from __future__ import annotations` to `session_start.py`.
Why: the hook runs under whatever interpreter `uv run --no-project` finds, and a crash would lose every session check, not just the new one. The fix is one line.

## 2026-12-04: Minor version bump to 1.6.0 for the stale-STATUS warning
Asked: What version does this change get?
Chose: `plugin.json` 1.6.0 and universal-rules v1.6.
Why: users will see a new warning, so it is a feature (minor), not a fix. The selftest requires major.minor to match.

## 2026-12-04: /build sends must-fix findings to the file's owner
Asked: The spec said must-fix review findings go back to the coder, max 2 rounds.
Chose: each finding goes to the agent that owns the file in the plan (coder for source, test-writer for tests, designer for `docs/design/`), still capped at 2 rounds, after which /build stops and reports. A finding on a file nobody owns stops the run.
Why: the coder isn't allowed to edit tests or design docs, so routing everything to it would either break least privilege or leave test bugs unfixable.

## 2026-12-04: /build triggers by phrase as well as by command
Asked: How should /project-format-toolkit:build start?
Chose: the slash command, plus "build this with the team" and "use the agent team".
Why: a run always stops at plan approval before any branch or edit, so an accidental trigger costs one architect run and nothing else.

## 2026-12-04: The orchestrator never edits files itself
Asked: What does the /build skill do in the main session?
Chose: it dispatches agents, runs git/gh, and checks that each agent changed only its assigned files, but makes no file edits itself. The plan's ownership table is the single source of who may change what.
Why: if the orchestrator patched files directly, nothing would review or own those edits, and the reviewers' findings couldn't be routed to an owner.

## 2026-12-04: Scribe and save-state share log formats by copy, checked by the selftest
Asked: Add a scribe agent that writes STATUS.md, docs/journal.md and docs/decisions.md, and keep the save-state skill, reusing the scribe's format.
Chose: both files spell out the formats (STATUS headings, Asked/Chose/Why). The selftest fails if the STATUS headings differ or either file drops the decision fields, and each file points at the other.
Why: the alternatives were save-state dispatching the scribe agent (slower and costlier for a skill meant to be quick) or save-state reading `agents/scribe.md` from the plugin folder (no confirmed way for a skill to locate it once installed). A copy with a drift check keeps both self-contained.

## 2026-12-04: Designer has no Bash; scribe has read-only Bash
Asked: Add a designer (writes only docs/design/) and a scribe (writes only the three log files), with least privilege.
Chose: designer gets Read, Grep, Glob, Write, Edit and no Bash, since specs never need a command run. scribe gets Bash for read-only `git log`/`git diff`/`gh pr view`, so it records what actually changed rather than only what reports claim. Both are `sonnet`; neither commits.
Why: Bash can't be path-limited in frontmatter, so it goes only to agents that need it.

## 2026-12-04: Agents look for the rules in two places
Asked: pr-reviewer and security-scanner read `.claude/universal-rules.md`, which doesn't exist in this repo. Make agents look in both places.
Chose: every agent, plus the `toolkit` and `start` skills, reads `.claude/universal-rules.md` and falls back to `skills/project-starter/templates/universal-rules.md`. The skills got the same fix because `/toolkit` in this repo printed "not set up with project-format-toolkit".
Why: scaffolded projects have the copied file; this repo imports the live template instead (see "The toolkit follows its own rules"). One fallback covers both without a special case per repo.

## 2026-12-04: A model per agent
Asked: Pick a `model` per agent where it helps: cheaper for scanning, stronger for planning.
Chose: architect `opus` (the plan steers everything after it), coder, test-writer and pr-reviewer `sonnet`, security-scanner `haiku` (pattern-matching over files). The docs confirm `model` accepts `sonnet`, `opus`, `haiku`, `fable`, `inherit` or a full model ID, and plugin agents honor it. The selftest rejects any other value.
Why: planning mistakes are the most expensive to fix later; scanning is wide but shallow.

## 2026-12-04: Build agents: one owner per file, no worktrees, no nesting
Asked: Add an orchestrated team of agents (architect, coder, test-writer, then designer, scribe and a build skill). Use worktree isolation only if Claude Code supports it, and give write access only to agents that need it.
Chose:
- The orchestrator will be a skill in the main session, not an agent. The docs say subagents *can* spawn subagents (up to 3 levels), so this is a choice, not a platform limit: the user's plan approval and the merge must happen in the conversation the user is watching. No agent lists the `Agent` tool; the selftest enforces it.
- No `isolation: worktree`, although the field exists. Each worktree is its own branch, which the orchestrator would have to merge back. Instead the architect's plan gives every file exactly one owner, so parallel agents can share one branch without conflicts.
- Least privilege: architect, pr-reviewer and security-scanner have no Write or Edit. coder and test-writer do, and each has an `## Allowed paths` section; the selftest fails any agent with Write/Edit and no such list. Bash can't be limited by path in frontmatter, so for shell commands the limit lives in the prompt (no commits, pushes or branch changes; the main session does those).
- test-writer writes from the plan's interfaces and is told not to read the coder's changes, so the code isn't only checked by its author.
Why: separate reviewers and planners catch more than one agent checking its own work. Plan-level file ownership is simpler and more predictable than merging worktrees.

## 2026-11-06: Branch → PR → squash-merge for every change (supersedes "commit directly to main")
Asked: Should the plugin's conventions switch from committing directly to main to a branch system, so anyone opening the repo can follow each change? And should Claude say where and how it will edit, and on which branch, before it starts?
Chose:
- Every change gets a `type/short-name` branch and a PR, and is squash-merged once CI passes. Never commit or push to main; the only exception is a new repo's first commit.
- Squash merges, so each PR becomes one Conventional Commit on main that links to the PR. The repo allows squash only, and the squash commit uses the PR title and body. Rebase merges (more detail on main) and merge commits (history branches) were the other options.
- New rule: before starting a change, Claude names the branch, lists the files and how each will change, and waits for the user's OK.
- Gates: the Claude hook blocks commits and pushes to main; pre-commit `no-commit-to-branch` blocks commits to main for anyone; CI checks the PR title; branch protection requires a PR that passed CI.
- Unfinished work at shutdown is committed to its branch and pushed as a draft PR. This replaces the stash and `wip/` options, so interview question 6 is gone.
Why: GitHub shows PRs prominently, and a PR records what changed, why, how it was tested and what CI said. A trunk of direct commits is hard to follow for someone new to the repo. Squash keeps main readable as one line per change. Announcing the plan first lets the user catch a wrong approach before any work is done.

## 2026-11-06: The toolkit follows its own rules
Asked: Should project-format-toolkit follow the rules it describes, and may Claude commit to GitHub when new features work and are tested?
Chose:
- Adopt universal-rules in this repo, importing the plugin's live template (`skills/project-starter/templates/universal-rules.md`) rather than a copy, and run the hooks and commit checker from their template paths.
- Gates: Claude hooks (guard + session start), pre-commit (gitleaks + Conventional Commits), CI (gitleaks → ruff → selftest).
- `tests/selftest.sh` takes the place of pytest. There's no Postgres, `.env`, `config.yaml` or `data/`, because the plugin has no data or secrets.
- Claude commits and pushes to main without asking, but only once the selftest and ruff pass.
- A dev-only `pyproject.toml` (ruff, pre-commit, pyyaml) gives the repo a `.venv` and a lock file. The plugin's version stays in `plugin.json`.
Why: The user wants the toolkit to follow its own conventions, with automatic commits for working, tested features. Using the live source means every template change is tested on this repo first, before any scaffolded project gets it.

## 2026-11-06: Create .venv during project setup
Asked: Can project-format-toolkit also create .venv?
Chose: project-starter runs `uv venv .venv` before `uv add`, then `uv sync`, and checks that `uv run python` resolves inside `.venv`. The SessionStart hook warns when `.venv` is missing, and the start skill creates it with `uv sync`.
Why: `.venv` is gitignored, so every clone needs it recreated. Making it an explicit step, with a check, catches a missing or broken environment early instead of failing later in `uv run`.
