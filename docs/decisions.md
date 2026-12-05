# Decisions
_Newest first. One entry per decision: what was asked, what we chose, why. Never edit old entries. Add a new one that supersedes them._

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
