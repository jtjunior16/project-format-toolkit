# Justin Here
This is a plugin you can install and it will auto format your project into a standardized format and it has rules and checks it automatically does while developing / committing.

# project-format-toolkit: a project starter plugin for Claude Code

Scaffolds new repos with one set of conventions, enforced in two layers:
- **Gates** guarantee: Claude hooks, git hooks, CI, `.gitignore`.
- **Judgment** covers what gates can't see: universal rules, skills, review agents.

## What's inside
| Path | Kind | Purpose |
|---|---|---|
| `skills/project-starter/` | skill | `/project-format-toolkit:project-starter`: interview, then scaffold, then turn on the gates |
| `skills/project-starter/scripts/scaffold.py` | script | Deterministic file writer (`new`, `sync`, `patch-alembic`) |
| `skills/project-starter/templates/` | templates | Everything copied into a new repo, including `universal-rules.md` |
| `skills/start/` | skill | `/project-format-toolkit:start`: start-of-session report |
| `skills/save-state/` | skill | `/project-format-toolkit:save-state`: end-of-session save |
| `skills/toolkit/` | skill | `/project-format-toolkit:toolkit`: list commands and trigger phrases |
| `skills/sync-rules/` | skill | `/project-format-toolkit:sync-rules`: update copied files in an existing project |
| `skills/build/` | skill | `/project-format-toolkit:build`: runs the agent team for one change (plan → your OK → build → review → PR → logs → merge) |
| `hooks/` | plugin hook | SessionStart hook that prints `~/.claude/lessons/INDEX.md` (cross-project lessons) into every session where the plugin is enabled. Silent if the file doesn't exist |
| `agents/architect.md` | agent | Turns a request into a plan: files with one owner agent each, interfaces, tests, risks, branch and PR title (read-only) |
| `agents/coder.md` | agent | Implements one task, editing only the files the plan assigns to it, then runs lint and tests |
| `agents/test-writer.md` | agent | Writes tests from the plan, not from the coder's code, editing only test files |
| `agents/designer.md` | agent | Writes UI specs, screen flows and copy, editing only `docs/design/` |
| `agents/scribe.md` | agent | Records a run in `STATUS.md`, `docs/journal.md` and `docs/decisions.md`, editing only those |
| `agents/pr-reviewer.md` | agent | Reviews changes against the rules (read-only) |
| `agents/security-scanner.md` | agent | Finds secrets, PII and unsafe patterns that gates miss (read-only) |

**Live vs. copied:** skills and agents update when you update the plugin. Files written into a repo (rules, hook scripts, templates) only update when you run `/project-format-toolkit:sync-rules` in that repo.

## Install

Once per machine:

```bash
# Prerequisites: Claude Code, Docker Desktop, uv, gh (then: gh auth login)

# Test locally, without installing:
claude plugin validate ./project-format-toolkit
claude --plugin-dir ./project-format-toolkit

# Or install from GitHub (after pushing this repo):
/plugin marketplace add <your-github-username>/<this-repo>
/plugin install project-format-toolkit@jt-plugins
```

## Start a new project
```bash
mkdir my-project && cd my-project && git init -b main
claude
> /project-format-toolkit:project-starter
```

### Private repos (the default)
The interview asks whether the repo is **private** (default) or **public**, and records the answer in CLAUDE.md as `Repo visibility:`. project-starter then creates the GitHub repo with `gh repo create --private` (or `--public`).

GitHub's free plan doesn't offer branch protection on private repos, so in private mode:
- main is guarded by the Claude hook and the `no-commit-to-branch` git hook. Both block direct commits to main, but a clone without the hooks installed could still push to it.
- project-starter skips the branch-protection step instead of trying it and getting a 403, and records the gap once in STATUS.md's open questions.
- `/project-format-toolkit:start` shows protection as `n/a (private)` instead of flagging it. On public repos it checks that main is protected and warns if it isn't.
- CI is limited to about 2,000 free GitHub Actions minutes a month (public repos have no limit).

Projects scaffolded before v1.8 have no visibility line and are treated as private. `/project-format-toolkit:sync-rules` offers to add the line.

## Develop the project-format-toolkit itself
This repo follows its own rules (see `CLAUDE.md`). One-time setup after cloning:
```bash
uv sync                                                            # creates .venv with ruff, pre-commit, pyyaml
uv run pre-commit install --hook-type pre-commit --hook-type commit-msg
```
- Every change goes through a branch and a PR that's squash-merged once CI passes. main is protected, so the history on main is one commit per PR, each linking to its PR.
- Edit the templates, then bump `version` in `.claude-plugin/plugin.json` and the version line at the top of `templates/universal-rules.md`.
- Run the self-test: `uv run bash tests/selftest.sh` (plain `bash tests/selftest.sh` works too). It scaffolds a throwaway repo and exercises every hook.
