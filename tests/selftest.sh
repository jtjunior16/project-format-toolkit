#!/usr/bin/env bash
# Self-test for project-format-toolkit: scaffolds throwaway repos and exercises every gate.
set -u   # no pipefail: `cmd | grep -q` would flake on SIGPIPE
KIT="$(cd "$(dirname "$0")/.." && pwd)"
SCAFFOLD="$KIT/skills/project-starter/scripts/scaffold.py"
TMP="$(mktemp -d)"; trap 'rm -rf "$TMP"' EXIT
# Find a Python that actually runs. The Windows Store "python3" stub exists on PATH but fails.
# Fall back to uv, which the kit requires anyway (and which adds PyYAML for the YAML check).
PY=""
for c in python3 python; do
  if command -v "$c" >/dev/null && "$c" -c 'import sys' >/dev/null 2>&1; then PY="$(command -v "$c")"; break; fi
done
if [[ -z $PY ]]; then
  command -v uv >/dev/null || { echo "selftest needs python3, python or uv on PATH"; exit 1; }
  mkdir -p "$TMP/bin"
  printf '#!/usr/bin/env bash\nexec uv run --quiet --no-project --with pyyaml python "$@"\n' > "$TMP/bin/python"
  chmod +x "$TMP/bin/python"; PY="$TMP/bin/python"
  echo "(no python on PATH: using uv run --no-project python)"
fi
pass=0; fail=0
ok()   { echo "  ✓ $1"; pass=$((pass+1)); }
bad()  { echo "  ✗ $1"; fail=$((fail+1)); }
expect() { # expect <0|2> <description> <json>
  local want=$1 desc=$2 json=$3 got
  echo "$json" | (cd "$P" && CLAUDE_PROJECT_DIR="$P" "$PY" .claude/hooks/guard.py) 2>/dev/null; got=$?
  [[ $got == "$want" ]] && ok "$desc" || bad "$desc (exit $got, want $want)"
}
bash_json() { "$PY" -c 'import json,sys; print(json.dumps({"tool_name":"Bash","tool_input":{"command":sys.argv[1]},"cwd":sys.argv[2]}))' "$1" "$P"; }
has_cr() { # lists files under $1 (a file or a dir, .git skipped) that contain a CR byte
  "$PY" -c 'import pathlib,sys; r=pathlib.Path(sys.argv[1]); fs=[r] if r.is_file() else [f for f in r.rglob("*") if f.is_file() and ".git" not in f.parts]; print(" ".join(str(f) for f in fs if b"\r" in f.read_bytes()))' "$1" | tr -d '\r'; }
file_json() { "$PY" -c 'import json,sys; print(json.dumps({"tool_name":sys.argv[1],"tool_input":{"file_path":sys.argv[2]},"cwd":sys.argv[3]}))' "$1" "$2" "$P"; }

echo "== Manifests"
for f in .claude-plugin/plugin.json .claude-plugin/marketplace.json hooks/hooks.json skills/project-starter/templates/claude/settings.json; do
  "$PY" -m json.tool "$KIT/$f" >/dev/null && ok "valid JSON: $f" || bad "invalid JSON: $f"
done
for s in "$KIT"/skills/*/SKILL.md "$KIT"/agents/*.md; do
  head -1 "$s" | grep -q '^---$' && grep -q '^description: ' "$s" && ok "frontmatter: ${s#$KIT/}" || bad "frontmatter: ${s#$KIT/}"
done

echo "== Agents (frontmatter, least privilege)"
fm() { tr -d '\r' < "$1" | awk 'NR==1&&/^---$/{f=1;next} f&&/^---$/{exit} f' | sed -n "s/^$2: *//p" | head -1; }
allowed_paths() { # bullet lines under "## Allowed paths", up to the next heading
  tr -d '\r' < "$1" | awk '/^## Allowed paths/{f=1;next} /^## /{f=0} f&&/^- /' | wc -l | tr -d ' '; }
check_agent() { # prints the first problem with agent file $1, or nothing if it's valid
  local a=$1 base name tools model
  base=$(basename "$a" .md); name=$(fm "$a" name); tools=$(fm "$a" tools); model=$(fm "$a" model)
  [[ -n $name ]] || { echo "no name"; return; }
  [[ $name == "$base" ]] || { echo "name '$name' != file name '$base'"; return; }
  [[ -n $(fm "$a" description) ]] || { echo "no description"; return; }
  [[ -n $tools ]] || { echo "no tools (an agent without tools inherits all of them)"; return; }
  echo "$tools" | grep -qw Agent && { echo "lists the Agent tool (agents must not spawn agents)"; return; }
  if [[ -n $model ]] && ! [[ $model =~ ^(sonnet|opus|haiku|fable|inherit|claude-[a-z0-9.-]+)$ ]]; then
    echo "unknown model '$model'"; return; fi
  if echo "$tools" | grep -qwE 'Write|Edit' && [[ $(allowed_paths "$a") == 0 ]]; then
    echo "has Write/Edit but no '## Allowed paths' list"; fi
}
for a in "$KIT"/agents/*.md; do
  why=$(check_agent "$a"); [[ -z $why ]] && ok "agent: ${a#$KIT/}" || bad "agent: ${a#$KIT/}: $why"
done
mkdir -p "$TMP/agents"
printf -- '---\nname: sloppy\ndescription: x\ntools: Read, Write\n---\nBody\n' > "$TMP/agents/sloppy.md"
[[ $(check_agent "$TMP/agents/sloppy.md") == *"Allowed paths"* ]] && ok "rejects writer without allowed paths" || bad "writer without allowed paths accepted"
printf -- '---\nname: nester\ndescription: x\ntools: Read, Agent\n---\n' > "$TMP/agents/nester.md"
[[ $(check_agent "$TMP/agents/nester.md") == *"Agent tool"* ]] && ok "rejects agent that spawns agents" || bad "Agent tool accepted"
printf -- '---\nname: open\ndescription: x\n---\n' > "$TMP/agents/open.md"
[[ $(check_agent "$TMP/agents/open.md") == *"no tools"* ]] && ok "rejects agent without tools" || bad "missing tools accepted"
printf -- '---\nname: odd\ndescription: x\ntools: Read\nmodel: gpt-4\n---\n' > "$TMP/agents/odd.md"
[[ $(check_agent "$TMP/agents/odd.md") == *"unknown model"* ]] && ok "rejects unknown model" || bad "unknown model accepted"

echo "== Log formats (scribe agent and save-state skill agree)"
status_fmt() { # the headings of the STATUS.md template a file documents
  tr -d '\r' < "$1" | awk '/^# Status$/{f=1} f&&/^```/{exit} f&&/^(# |## |_Last saved)/'; }
SCRIBE="$KIT/agents/scribe.md"; SAVE="$KIT/skills/save-state/SKILL.md"
[[ -n $(status_fmt "$SCRIBE") && $(status_fmt "$SCRIBE") == "$(status_fmt "$SAVE")" ]] \
  && ok "same STATUS.md headings" || bad "STATUS.md format differs between scribe.md and save-state"
for f in "$SCRIBE" "$SAVE"; do
  grep -q 'Asked' "$f" && grep -q 'Chose' "$f" && grep -q 'Why' "$f" \
    && ok "decisions use Asked/Chose/Why: ${f#$KIT/}" || bad "decision fields missing: ${f#$KIT/}"
done
sed 's/^## Next steps$/## Todo/' "$SCRIBE" > "$TMP/scribe-drift.md"
[[ $(status_fmt "$TMP/scribe-drift.md") != "$(status_fmt "$SAVE")" ]] && ok "detects STATUS format drift" || bad "drift not detected"

echo "== build orchestrator"
missing=""
for ref in $(cat "$KIT"/skills/*/SKILL.md "$KIT"/agents/*.md "$KIT/README.md" "$KIT/skills/project-starter/templates/universal-rules.md" \
  | tr -d '\r' | grep -oE 'project-format-toolkit:[a-z][a-z-]*' | sort -u); do
  n=${ref#project-format-toolkit:}
  [[ -f "$KIT/agents/$n.md" || -f "$KIT/skills/$n/SKILL.md" ]] || missing="$missing $n"
done
[[ -z $missing ]] && ok "every project-format-toolkit:<name> reference exists" || bad "unknown agent/skill referenced:$missing"
BUILD="$KIT/skills/build/SKILL.md"
grep -q "wait for the user's OK" "$BUILD" && ok "build stops for plan approval" || bad "build lost its approval stop"
grep -q "at most 2 rounds" "$BUILD" && ok "build caps fix rounds at 2" || bad "build lost its fix-round cap"
awk '/^## 9\./{f=1} f&&/gh run list --commit/{r=1} f&&/gh pr checks --watch/{print (r?"ok":"early"); exit}' "$BUILD" | grep -q ok \
  && ok "build waits for the latest commit's CI run before watching" || bad "build watches CI before the new run exists"
grep -q "New text must not overlap existing messages" "$KIT/agents/architect.md" \
  && ok "architect checks new text against existing messages" || bad "architect lost its message-overlap check"
grep -q "Stop and ask the user whenever any agent reports" "$BUILD" && ok "build stops on blockers" || bad "build lost its blocker stop"
undispatched=""
for a in architect coder test-writer designer pr-reviewer security-scanner scribe; do
  grep -q "project-format-toolkit:$a" "$BUILD" || undispatched="$undispatched $a"
done
[[ -z $undispatched ]] && ok "build dispatches every agent" || bad "build never dispatches:$undispatched"
grep -q '/project-format-toolkit:build' "$KIT/skills/project-starter/templates/universal-rules.md" && ok "§7 lists /build" || bad "§7 missing /build"
RULES="$KIT/skills/project-starter/templates/universal-rules.md"
grep -qF '**Every PR updates `STATUS.md`**' "$RULES" && grep -qF 'Overwrite it in every PR, before opening the PR' "$RULES" \
  && ok "rules: every PR updates STATUS.md" || bad "rules: STATUS-in-every-PR rule missing"
grep -qF 'Does the PR update `STATUS.md`' "$KIT/agents/pr-reviewer.md" && ok "pr-reviewer checks STATUS.md in PRs" || bad "pr-reviewer STATUS check missing"
grep -qF "Don't open a PR just to bump the date" "$KIT/skills/save-state/SKILL.md" && ok "save-state skips PR when STATUS is current" || bad "save-state STATUS-current skip missing"
for f in agents/scribe.md skills/save-state/SKILL.md skills/project-starter/templates/STATUS.md.tmpl; do
  grep -qF 'Updated in every PR and by /project-format-toolkit:save-state.' "$KIT/$f" && ok "status line: $f" || bad "status line outdated: $f"
done

kit_v=$("$PY" -c 'import json,sys; print(json.load(open(sys.argv[1]))["version"])' "$KIT/.claude-plugin/plugin.json")
rules_v=$(head -1 "$KIT/skills/project-starter/templates/universal-rules.md" | sed -n 's/.*universal-rules v\([0-9.]*\).*/\1/p')
grep -qF '**Repo visibility: public | private (default: private).**' "$RULES" && ok "rules: repo visibility line" || bad "rules: repo visibility line missing"
PS="$KIT/skills/project-starter/SKILL.md"
grep -qF -- '--visibility <private|public>' "$PS" && grep -qF 'gh repo create <name> --private' "$PS" && grep -qF '**Private repo: skip this step.**' "$PS" \
  && ok "project-starter: asks visibility, creates --private, skips protection when private" || bad "project-starter private mode missing"
grep -qF 'Never warn about missing branch protection on a private repo.' "$KIT/skills/start/SKILL.md" && grep -qF 'n/a (private)' "$KIT/skills/start/SKILL.md" \
  && ok "start: no protection warning for private repos" || bad "start private-repo handling missing"
[[ ${kit_v%.*} == "$rules_v" ]] && ok "versions agree: plugin $kit_v, rules v$rules_v" \
  || bad "plugin.json $kit_v vs universal-rules v$rules_v: bump both (major.minor must match)"

echo "== Lessons hook (plugin SessionStart)"
LH="$KIT/hooks/lessons_index.py"
"$PY" -c 'import json,sys,os; d=json.load(open(sys.argv[1])); cmds=[h["command"] for g in d["hooks"]["SessionStart"] for h in g["hooks"]]; sys.exit(0 if any("${CLAUDE_PLUGIN_ROOT}/hooks/lessons_index.py" in c for c in cmds) and os.path.isfile(sys.argv[2]) else 1)' "$KIT/hooks/hooks.json" "$LH" \
  && ok "hooks.json runs hooks/lessons_index.py on SessionStart" || bad "hooks.json does not point at lessons_index.py"
lessons() { CLAUDE_LESSONS_DIR="$1" "$PY" "$LH"; echo "EXIT=$?"; }
out=$(lessons "$TMP/no-lessons"); [[ $out == "EXIT=0" ]] && ok "lessons: missing folder, silent, exit 0" || bad "lessons: missing folder printed: $out"
L="$TMP/lessons"; mkdir -p "$L"; printf '# Lessons index\n\n' > "$L/INDEX.md"
out=$(lessons "$L"); [[ $out == "EXIT=0" ]] && ok "lessons: index with no entries, silent" || bad "lessons: empty index printed: $out"
printf '# Lessons index\n- windows.md: PS 5.1 native stderr becomes an error\n' > "$L/INDEX.md"
out=$(lessons "$L"); [[ $out == *"Cross-project lessons"* && $out == *"windows.md: PS 5.1"* && $out != *"not shown"* && $out == *"EXIT=0" ]] \
  && ok "lessons: prints header and index" || bad "lessons: index not printed"
{ echo "# Lessons index"; for i in $(seq 1 70); do echo "- t.md: lesson $i"; done; } > "$L/INDEX.md"
out=$(lessons "$L"); [[ $out == *"lesson 59"* && $out != *"lesson 60"* && $out == *"11 not shown"* && $out == *"EXIT=0" ]] \
  && ok "lessons: over 60 lines, shows 60 and warns" || bad "lessons: size limit not applied"
printf '\xff\xfe- bad bytes\n' > "$L/INDEX.md"
out=$(lessons "$L"); [[ $out == *"EXIT=0" ]] && ok "lessons: bad bytes never fail the session" || bad "lessons: bad bytes exit nonzero"

echo "== PR body check (Lessons section)"
PB="$KIT/skills/project-starter/templates/scripts/check_pr_body.py"
body() { printf "$1" > "$TMP/body.md"; "$PY" "$PB" "$TMP/body.md" 2>/dev/null; }
body '## What\nx\n\n## Lessons for other projects\nNone\n' && ok "PR body: None passes" || bad "PR body: None rejected"
body '## What\nx\n\n## Lessons for other projects\n- When X, do Y, because Z.\n\n## Extra\n' && ok "PR body: a lesson passes" || bad "PR body: lesson rejected"
body '## What\r\nx\r\n\r\n## Lessons for other projects\r\nNone\r\n' && ok "PR body: CRLF body passes" || bad "PR body: CRLF rejected"
body '## What\nx\n\n## How tested\nselftest\n' && bad "PR body: missing section passed" || ok "PR body: missing section fails"
body '## What\nx\n\n## Lessons for other projects\n<!-- None, or the lessons -->\n\n## Next\nNone\n' && bad "PR body: comment-only section passed" || ok "PR body: comment-only section fails"
for f in .github/pull_request_template.md skills/project-starter/templates/github/pull_request_template_B.md skills/project-starter/templates/github/pull_request_template_C.md; do
  grep -qx '## Lessons for other projects' "$KIT/$f" && ok "PR template has Lessons section: $f" || bad "PR template missing Lessons section: $f"
done
grep -q 'check_pr_body.py' "$KIT/.github/workflows/ci.yml" && grep -q "'skip-lessons'" "$KIT/.github/workflows/ci.yml" \
  && ok "plugin CI checks the Lessons section, skip-lessons skips it" || bad "plugin CI Lessons step missing"
grep -qF '**Every PR body ends with `## Lessons for other projects`**' "$RULES" && grep -qF '**The five tests.**' "$RULES" && grep -qF '~/.claude/lessons/' "$RULES" \
  && ok "rules: Lessons section, five tests and store" || bad "rules: lessons rules missing"
grep -q 'Lessons for other projects' "$KIT/skills/save-state/SKILL.md" && ! grep -q -- '--fill' "$KIT/skills/save-state/SKILL.md" \
  && ok "save-state PR bodies include the Lessons section" || bad "save-state still uses --fill (no Lessons section)"
grep -q 'before v1.9' "$KIT/skills/sync-rules/SKILL.md" && grep -q 'skip-lessons' "$KIT/skills/sync-rules/SKILL.md" \
  && ok "sync-rules tells pre-1.9 projects what to change by hand" || bad "sync-rules v1.9 step missing"

echo "== Scaffold (postgres, template C)"
P="$TMP/pg"; mkdir -p "$P"; git -C "$P" init -q -b main
"$PY" "$SCAFFOLD" new --target "$P" --name churn-analysis --purpose "Why churn rose in Q3" \
  --database postgres --pr-template C --why "Test run" >/dev/null && ok "scaffold new" || bad "scaffold new"
for f in CLAUDE.md STATUS.md README.md .claude/universal-rules.md .claude/settings.json .claude/hooks/guard.py \
  .claude/hooks/session_start.py .github/workflows/ci.yml .github/pull_request_template.md docker-compose.yml \
  .env.example .gitignore .gitattributes config.yaml pyproject.toml .pre-commit-config.yaml scripts/sync_env.py \
  scripts/check_commit_msg.py scripts/check_pr_body.py docs/decisions.md docs/journal.md tests/test_smoke.py; do
  [[ -f "$P/$f" ]] || bad "missing $f"
done; ok "all expected files present"
! grep -rqE '{{[A-Z_]+}}' "$P" --exclude-dir=.git && ok "no unfilled placeholders" || bad "unfilled placeholders"
grep -q "Data impact" "$P/.github/pull_request_template.md" && ok "PR template C used" || bad "PR template"
grep -q "services:" "$P/.github/workflows/ci.yml" && ok "CI has postgres service" || bad "CI postgres"
grep -q "pull_request.title" "$P/.github/workflows/ci.yml" && ok "CI checks PR title" || bad "CI PR title check"
gate=$(grep -m1 'grep -qx STATUS.md' "$P/.github/workflows/ci.yml" | sed 's/^ *//')
kit_gate=$(grep -m1 'grep -qx STATUS.md' "$KIT/.github/workflows/ci.yml" | sed 's/^ *//')
[[ -n $gate && $gate == "$kit_gate" ]] && ok "CI STATUS.md gate in project and plugin CI" || bad "CI STATUS.md gate missing or differs"
grep -q "skip-status" "$P/.github/workflows/ci.yml" && grep -q "labeled, unlabeled" "$P/.github/workflows/ci.yml" \
  && ok "CI STATUS gate: skip-status label re-runs" || bad "CI STATUS gate label handling"
grep -q 'uv run --no-project python scripts/check_pr_body.py' "$P/.github/workflows/ci.yml" && grep -q "'skip-lessons'" "$P/.github/workflows/ci.yml" \
  && ok "project CI checks the Lessons section, skip-lessons skips it" || bad "project CI Lessons step missing"
grep -qx '## Lessons for other projects' "$P/.github/pull_request_template.md" && ok "scaffolded PR template has Lessons section" || bad "scaffolded PR template missing Lessons"
G="$TMP/gate"; mkdir -p "$G"; git -C "$G" init -q -b main
gc() { git -C "$G" -c user.email=t@t -c user.name=t commit -qm "$1" --no-verify; }
echo a > "$G/a.txt"; echo s > "$G/STATUS.md"; git -C "$G" add -A; gc "chore: base"
base=$(git -C "$G" rev-parse HEAD)
echo b >> "$G/a.txt"; git -C "$G" add -A; gc "feat: no status"
(cd "$G" && BASE=$base bash -c "$gate") >/dev/null 2>&1 && bad "CI STATUS gate passed a PR without STATUS.md" || ok "CI STATUS gate fails a PR without STATUS.md"
echo t >> "$G/STATUS.md"; git -C "$G" add -A; gc "docs: status"
(cd "$G" && BASE=$base bash -c "$gate") >/dev/null 2>&1 && ok "CI STATUS gate passes a PR that updates STATUS.md" || bad "CI STATUS gate failed a PR with STATUS.md"
grep -q "no-commit-to-branch" "$P/.pre-commit-config.yaml" && ok "git hook blocks commits to main" || bad "no-commit-to-branch missing"
! grep -q '>>>' "$P/.github/workflows/ci.yml" && ok "CI markers stripped" || bad "CI markers left"
"$PY" -c "import yaml,sys; [yaml.safe_load(open(f)) for f in sys.argv[1:]]" \
  "$P/.github/workflows/ci.yml" "$P/docker-compose.yml" "$P/.pre-commit-config.yaml" "$P/config.yaml" 2>/dev/null \
  && ok "YAML parses" || echo "  - YAML check skipped (no PyYAML)"
"$PY" "$SCAFFOLD" new --target "$P" --name x --purpose y | grep -q SKIP && ok "never overwrites" || bad "overwrote files"
crlf=$(has_cr "$P"); [[ -z $crlf ]] && ok "scaffolded files use LF line endings" || bad "CRLF in: $crlf"
grep -q '^- Repo visibility: private (default)' "$P/CLAUDE.md" && ok "visibility defaults to private in CLAUDE.md" || bad "CLAUDE.md visibility default"
[[ $(grep -c 'no branch protection' "$P/STATUS.md") == 1 ]] && grep -q '2,000 free CI minutes' "$P/STATUS.md" \
  && ok "private STATUS.md notes the protection gap once, and CI minutes" || bad "private STATUS.md note"
! grep -q 'None yet' "$P/STATUS.md" && ! grep -qE '>>>|<<<' "$P/STATUS.md" && ok "private STATUS.md: no placeholder or markers" || bad "private STATUS.md leftovers"

echo "== Scaffold (files only, template B, issues on)"
Q="$TMP/files"; mkdir -p "$Q"
"$PY" "$SCAFFOLD" new --target "$Q" --name quick --purpose "One-off export analysis" --database files --issues yes --visibility public >/dev/null
grep -q '^- Repo visibility: public' "$Q/CLAUDE.md" && ok "--visibility public recorded in CLAUDE.md" || bad "CLAUDE.md public visibility"
! grep -q 'branch protection' "$Q/STATUS.md" && grep -q 'None yet' "$Q/STATUS.md" && ok "public STATUS.md has no protection-gap note" || bad "public STATUS.md note"
[[ ! -f "$Q/docker-compose.yml" ]] && ok "no docker-compose for files-only" || bad "compose written"
! grep -q "services:" "$Q/.github/workflows/ci.yml" && ok "CI has no postgres service" || bad "CI service present"
! grep -q "POSTGRES" "$Q/.env.example" && ok ".env.example has no db keys" || bad "db keys present"
[[ -f "$Q/.github/ISSUE_TEMPLATE/bug.md" ]] && ok "issue templates when issues=yes" || bad "issue templates"

echo "== guard.py (Claude hook)"
expect 2 "Read .env blocked"            "$(file_json Read "$P/.env")"
expect 2 "Edit .env.local blocked"      "$(file_json Edit "$P/.env.local")"
expect 0 "Read .env.example allowed"    "$(file_json Read "$P/.env.example")"
expect 0 "Read normal file allowed"     "$(file_json Read "$P/config.yaml")"
expect 2 "cat .env blocked"             "$(bash_json 'cat .env')"
expect 2 "grep KEY .env blocked"        "$(bash_json 'grep STRIPE .env')"
expect 2 "echo >> .env blocked"         "$(bash_json 'echo X=1 >> .env')"
expect 0 "cat .env.example allowed"     "$(bash_json 'cat .env.example')"
expect 0 "sync_env.py allowed"          "$(bash_json 'uv run --no-project python scripts/sync_env.py --check')"
expect 2 "PowerShell Get-Content .env blocked" "$("$PY" -c 'import json,sys; print(json.dumps({"tool_name":"PowerShell","tool_input":{"command":"Get-Content .env"},"cwd":sys.argv[1]}))' "$P")"
expect 2 "Windows path .env blocked"   "$(file_json Read 'C:\\proj\\.env')"
expect 0 "uv --env-file .env allowed"   "$(bash_json 'uv run --env-file .env alembic upgrade head')"
# .env mentioned only as text (quoted args, comments, heredoc bodies) is data, not a file
expect 0 "sed with .env in replacement text allowed" "$(bash_json "sed -i 's/^# db url\$/# db url (.env locally, CI env in GitHub Actions)/' migrations/env.py")"
expect 0 "git check-ignore .env allowed" "$(bash_json 'git check-ignore -q .env && echo ok')"
expect 0 "git status/ls-files .env allowed" "$(bash_json 'git status --short .env; git ls-files .env')"
expect 0 "heredoc PR body mentioning .env allowed" "$(bash_json "$(printf 'cat > pr.md <<%sEOF%s\n## What\nAPI keys stay in .env\nEOF\ngh pr create --title "fix: x" --body-file pr.md' "'" "'")")"
expect 0 "commit message mentioning .env allowed" "$(bash_json 'git commit -m "docs: keep secrets in .env"')"
expect 0 "comment mentioning .env allowed" "$(bash_json 'ls -a  # check for .env by eye')"
expect 2 "python heredoc reading .env blocked" "$(bash_json "$(printf "python - <<'EOF'\nprint(open('.env').read())\nEOF")")"
expect 2 "uv run python -c reading .env blocked" "$(bash_json "uv run --no-project python -c \"print(open('.env').read())\"")"
expect 2 "bash -c 'cat .env' blocked" "$(bash_json "bash -c 'cat .env'")"
expect 2 "quoted .env path blocked" "$(bash_json 'cat ".env"')"
expect 2 "\$(cat .env) in double quotes blocked" "$(bash_json 'echo "$(cat .env)"')"
expect 2 "\$(cat .env) in unquoted heredoc blocked" "$(bash_json "$(printf 'cat > x.md <<EOF\n$(cat .env)\nEOF')")"
expect 2 "git ls-files .env piped to cat blocked" "$(bash_json 'git ls-files .env | xargs cat')"
expect 2 "sed -i on .env blocked" "$(bash_json "sed -i 's/a/b/' .env")"
expect 2 "redirect into .env blocked" "$(bash_json 'echo "X=1" > .env')"
expect 2 "source .env blocked" "$(bash_json 'source .env && env')"
expect 2 "dot .env blocked" "$(bash_json '. .env')"
expect 0 "cp template → .env (new)"     "$(bash_json 'cp .env.example .env')"
touch "$P/.env"
expect 2 "cp over existing .env blocked" "$(bash_json 'cp .env.example .env')"
expect 0 "first push to main allowed (no origin/main yet)" "$(bash_json 'git push -u origin main')"
expect 0 "first commit in empty repo allowed" "$(bash_json 'git commit -m "chore: scaffold"')"
expect 2 "push --force blocked"         "$(bash_json 'git push --force origin feat/x')"
expect 2 "push -f blocked"              "$(bash_json 'git push -f')"
expect 2 "lease to main blocked"        "$(bash_json 'git push --force-with-lease origin main')"
expect 2 "lease while on main blocked"  "$(bash_json 'git push --force-with-lease')"
expect 0 "lease to feature allowed"     "$(bash_json 'git push --force-with-lease origin feat/churn-by-plan')"
expect 2 "+refspec force blocked"       "$(bash_json 'git push origin +feat/x')"
expect 0 "good branch name"             "$(bash_json 'git checkout -b feat/churn-by-plan')"
expect 2 "wip/ is not a branch type"    "$(bash_json 'git switch -c wip/churn-model')"
expect 2 "bad branch name blocked"      "$(bash_json 'git checkout -b mybranch')"
expect 2 "uppercase branch blocked"     "$(bash_json 'git switch -c feat/Churn_Model')"
expect 0 "git branch -d allowed"        "$(bash_json 'git branch -d feat/old-thing')"
expect 0 "git branch (list) allowed"    "$(bash_json 'git branch')"
expect 0 "malformed input never blocks" "not json"

echo "== check_commit_msg.py (git commit-msg hook)"
cm() { echo "$2" > "$TMP/msg"; "$PY" "$P/scripts/check_commit_msg.py" "$TMP/msg" 2>/dev/null; local g=$?; [[ $g == "$1" ]] && ok "$3" || bad "$3 (exit $g)"; }
cm 0 "feat: add CSV export" "feat: accepted"
cm 0 "data(migrations): add email column" "scoped data: accepted"
cm 0 "fix!: change churn definition" "breaking marker accepted"
cm 1 "updated stuff" "free-form rejected"
cm 1 "feature: add x" "unknown type rejected"
cm 1 "feat:missing space" "missing space rejected"
cm 0 "Merge branch 'x'" "git merge message allowed"

echo "== sync_env.py"
rm -f "$P/.env"
(cd "$P" && "$PY" scripts/sync_env.py >/dev/null) && [[ -f "$P/.env" ]] && ok "creates .env" || bad "create .env"
(cd "$P" && "$PY" scripts/sync_env.py --check) | grep -q "BLANK_KEYS" && ok "--check reports blank key names" || bad "--check"
printf 'POSTGRES_USER=me\nPOSTGRES_PASSWORD=s3cret-value\nPOSTGRES_DB=db\nDATABASE_URL=x\n' > "$P/.env"
echo "STRIPE_API_KEY=" >> "$P/.env.example"
out=$(cd "$P" && "$PY" scripts/sync_env.py)
echo "$out" | grep -q STRIPE_API_KEY && grep -q '^STRIPE_API_KEY=$' "$P/.env" && ok "appends missing key, blank value" || bad "append"
! echo "$out" | grep -q "s3cret" && grep -q "s3cret-value" "$P/.env" && ok "never prints or clobbers values" || bad "values leaked/clobbered"

echo "== session_start.py"
(cd "$P" && git add -A >/dev/null && git -c user.email=t@t -c user.name=t commit -qm "chore: scaffold" --no-verify)
out=$(cd "$P" && CLAUDE_PROJECT_DIR="$P" "$PY" .claude/hooks/session_start.py)
echo "$out" | grep -q "project-format-toolkit session check" && ok "runs" || bad "runs"
echo "$out" | grep -q "hook not installed" && ok "warns: git hooks missing" || bad "hooks warning"
echo "$out" | grep -q ".venv is missing" && ok "warns: .venv missing" || bad ".venv warning"
mkdir -p "$P/.venv"
(cd "$P" && CLAUDE_PROJECT_DIR="$P" "$PY" .claude/hooks/session_start.py) | grep -q ".venv is missing" && bad ".venv warning when present" || ok "no .venv warning when present"
echo "$out" | grep -q "STRIPE_API_KEY" && ok "reports blank .env key by name" || bad ".env warning"
! echo "$out" | grep -q "s3cret" && ok "no secret values in context" || bad "secret leaked to context"
(cd "$P" && echo x > a.txt && git add a.txt && git -c user.email=t@t -c user.name=t commit -qm "feat: a" --no-verify)
(cd "$P" && CLAUDE_PROJECT_DIR="$P" "$PY" .claude/hooks/session_start.py) | grep -q "since STATUS.md" && ok "warns: unsaved session" || bad "stale STATUS warning"
# STATUS.md age warning (>7 days). Edit the working-tree STATUS.md only, restore from git after.
git -C "$P" ls-files --error-unmatch STATUS.md >/dev/null 2>&1 && ok "STATUS.md is committed in scaffold" || bad "STATUS.md not committed in scaffold"
daysago() { "$PY" -c 'import datetime as d,sys; print(d.date.today() + d.timedelta(days=int(sys.argv[1])))' "$((-$1))" | tr -d '\r'; }
age_run() { # age_run <first-line-of-STATUS.md>; prints hook output, restores STATUS.md
  printf '%s\n\n## Where things stand\n- test\n' "$1" > "$P/STATUS.md"
  (cd "$P" && CLAUDE_PROJECT_DIR="$P" "$PY" .claude/hooks/session_start.py; echo "EXIT=$?")
  git -C "$P" checkout -q -- STATUS.md
}
out=$(age_run "_Last saved: 2000-01-01 · Overwritten by save-state.")
echo "$out" | grep -qE "was last saved [0-9]+ days ago" && echo "$out" | grep -qF "(2000-01-01)" && ok "age warning: very old date" || bad "age warning: very old date"
echo "$out" | grep "days ago" | grep -q "since STATUS.md" && bad "age message must not contain 'since STATUS.md'" || ok "age message distinct from commits-since warning"
d8=$(daysago 8)
out=$(age_run "_Last saved: $d8")
echo "$out" | grep -q "was last saved 8 days ago" && echo "$out" | grep -qF "($d8)" && ok "age warning: 8 days warns" || bad "age warning: 8 days"
out=$(age_run "_Last saved: $(daysago 7)")
echo "$out" | grep -qE "days ago" && bad "exactly 7 days must not warn" || ok "age: exactly 7 days no warning"
out=$(age_run "_Last saved: $(daysago 0)")
echo "$out" | grep -qE "days ago" && bad "today must not warn" || ok "age: today no warning"
out=$(age_run "_Last saved: $d8 14:30")
echo "$out" | grep -q "8 days ago" && ok "age: trailing time accepted" || bad "age: trailing time"
out=$(age_run "_Last saved: $(daysago -30)")
! echo "$out" | grep -qE "days ago" && echo "$out" | grep -q "project-format-toolkit session check" && echo "$out" | grep -q "EXIT=0" && ok "age: future date no warning" || bad "age: future date"
out=$(age_run "_Last saved: someday")
! echo "$out" | grep -qE "days ago" && echo "$out" | grep -q "EXIT=0" && ok "age: malformed date, recent commit, no warning" || bad "age: malformed date"
echo "$out" | grep -q "project-format-toolkit session check" && ok "age: hook still prints header" || bad "age: header missing"
# git fallback: no date line, STATUS.md last committed in 2000
mkdir -p "$TMP/stale" && git -C "$TMP/stale" init -q -b main
printf '# Status\n\nno date line here\n' > "$TMP/stale/STATUS.md"
(cd "$TMP/stale" && git add STATUS.md && GIT_COMMITTER_DATE="2000-01-01T12:00:00" GIT_AUTHOR_DATE="2000-01-01T12:00:00" git -c user.email=t@t -c user.name=t commit -qm "docs: status" --no-verify)
out=$(cd "$TMP/stale" && CLAUDE_PROJECT_DIR="$TMP/stale" "$PY" "$P/.claude/hooks/session_start.py")
echo "$out" | grep -qE "was last saved [0-9]+ days ago" && echo "$out" | grep -qF "(2000-01-01)" && ok "age: falls back to git date of STATUS.md" || bad "age: git fallback"
# neither date line nor commit
mkdir -p "$TMP/fresh" && git -C "$TMP/fresh" init -q -b main
printf '# Status\n\nno date\n' > "$TMP/fresh/STATUS.md"
out=$(cd "$TMP/fresh" && CLAUDE_PROJECT_DIR="$TMP/fresh" "$PY" "$P/.claude/hooks/session_start.py"; echo "EXIT=$?")
! echo "$out" | grep -qE "days ago" && echo "$out" | grep -q "EXIT=0" && ok "age: no date and never committed, no warning, exit 0" || bad "age: no date source"

echo "== main changes only through PRs"
expect 2 "commit on main blocked"        "$(bash_json 'git commit -m "feat: x"')"
expect 2 "git -c … commit on main blocked" "$(bash_json 'git -c user.name=t commit -am "fix: y"')"
expect 2 "commit after && on main blocked" "$(bash_json 'git add -A && git commit -m "docs: z"')"
expect 0 "git log on main allowed"       "$(bash_json 'git log --oneline -3')"
expect 0 "switch -c then commit, starting on main, allowed" "$(bash_json 'git switch -c chore/x && git add a.txt && git commit -m "chore: x"')"
expect 0 "checkout -b then commit, starting on main, allowed" "$(bash_json 'git checkout -b fix/y; git commit -m "fix: y"')"
expect 2 "commit before switching away from main blocked" "$(bash_json 'git commit -m "feat: x" && git switch -c feat/x')"
git -C "$P" update-ref refs/remotes/origin/main HEAD   # main is published now
expect 2 "push on main blocked"          "$(bash_json 'git push')"
expect 2 "push origin main blocked"      "$(bash_json 'git push origin main')"
expect 2 "push origin HEAD on main blocked" "$(bash_json 'git push origin HEAD')"
expect 0 "delete remote branch allowed"  "$(bash_json 'git push origin --delete feat/old')"
git -C "$P" switch -q -c feat/churn-by-plan
expect 0 "commit on feature branch allowed" "$(bash_json 'git commit -m "feat: x"')"
expect 0 "push feature branch allowed"   "$(bash_json 'git push -u origin HEAD')"
expect 2 "push branch:main blocked"      "$(bash_json 'git push origin feat/churn-by-plan:main')"
expect 2 "push HEAD:main blocked"        "$(bash_json 'git push origin HEAD:main')"
expect 2 "switch main && commit blocked (from a branch)" "$(bash_json 'git switch main && git commit -m x')"
expect 2 "checkout main && commit blocked (from a branch)" "$(bash_json 'git checkout main && git commit -m x')"
expect 0 "checkout -- file && commit stays on branch" "$(bash_json 'git checkout -- a.txt && git commit -m "feat: x"')"
expect 2 "switch main && push blocked (from a branch)" "$(bash_json 'git switch main && git push')"
expect 2 "push --force blocked (from a branch)" "$(bash_json 'git push --force')"
expect 0 "branch name inside a heredoc body is not checked" "$(bash_json "$(printf "cat > pr.md <<'EOF'\nrun git checkout -b mybranch\nEOF")")"
(cd "$P" && CLAUDE_PROJECT_DIR="$P" "$PY" .claude/hooks/session_start.py) | grep -q "Work branch(es) in progress: feat/churn-by-plan"   && ok "session check lists work branches" || bad "work branch listing"
git -C "$P" switch -q main
echo change >> "$P/a.txt"
(cd "$P" && CLAUDE_PROJECT_DIR="$P" "$PY" .claude/hooks/session_start.py) | grep -q "Uncommitted changes on main"   && ok "session check warns: uncommitted changes on main" || bad "main changes warning"
git -C "$P" checkout -q -- a.txt

echo "== sync mode"
"$PY" "$SCAFFOLD" sync --target "$P" | grep -q "SAME   .claude/universal-rules.md" && ok "unchanged files: SAME" || bad "sync SAME"
echo "edited" >> "$P/.claude/universal-rules.md"
"$PY" "$SCAFFOLD" sync --target "$P" | grep -q "UPDATE .claude/universal-rules.md" && ok "edited copy restored" || bad "sync UPDATE"
"$PY" "$SCAFFOLD" sync --target "$P" | grep -q "SAME   .claude/settings.json" && ok "settings.json unchanged: SAME" || bad "settings.json SAME"
"$PY" -c 'import sys; p=sys.argv[1]; d=open(p,"rb").read().replace(b"\n",b"\r\n"); open(p,"wb").write(d)' "$P/.claude/settings.json"
[[ -n $(has_cr "$P/.claude/settings.json") ]] && "$PY" "$SCAFFOLD" sync --target "$P" | grep -q "SAME   .claude/settings.json" \
  && ok "CRLF copy of settings.json: SAME" || bad "CRLF settings.json reported DIFF"
"$PY" -c 'import json,sys; p=sys.argv[1]; d=json.load(open(p)); d["x-test"]=1; json.dump(d,open(p,"w"))' "$P/.claude/settings.json"
"$PY" "$SCAFFOLD" sync --target "$P" | grep -q "DIFF   .claude/settings.json" && ok "changed settings.json: DIFF" || bad "settings.json DIFF"
cp "$KIT/skills/project-starter/templates/claude/settings.json" "$P/.claude/settings.json"
"$PY" "$SCAFFOLD" sync --target "$P" --preflight | grep -q "^OK " && ok "sync preflight: OK on a project" || bad "sync preflight on a project"
K="$TMP/kit-copy"; mkdir -p "$K/.claude-plugin"; cp "$KIT/.claude-plugin/plugin.json" "$K/.claude-plugin/"
out=$("$PY" "$SCAFFOLD" sync --target "$K" 2>&1); rc=$?
[[ $rc != 0 && $out == *"REFUSED sync"*"source repo"* && ! -e "$K/.claude" && ! -e "$K/scripts" ]] \
  && ok "sync refuses the plugin's own repo, writes nothing" || bad "sync ran on the plugin repo (exit $rc)"
"$PY" "$SCAFFOLD" sync --target "$K" --preflight >/dev/null 2>&1 && bad "preflight passed the plugin repo" || ok "sync preflight refuses the plugin repo"
cp "$P/.claude/universal-rules.md" "$TMP/rules.bak"
"$PY" -c 'import sys; p=sys.argv[1]; t=open(p,encoding="utf-8").read().split("\n",1); open(p,"w",encoding="utf-8",newline="\n").write("<!-- universal-rules v99.0 · test -->\n"+t[1])' "$P/.claude/universal-rules.md"
out=$("$PY" "$SCAFFOLD" sync --target "$P" 2>&1); rc=$?
[[ $rc != 0 && $out == *"REFUSED sync"*"downgrade"* ]] && head -1 "$P/.claude/universal-rules.md" | grep -q "v99.0" \
  && ok "sync refuses a rules downgrade, leaves the file" || bad "sync downgraded newer rules (exit $rc)"
cp "$TMP/rules.bak" "$P/.claude/universal-rules.md"
grep -q -- "--preflight" "$KIT/skills/sync-rules/SKILL.md" && grep -q "REFUSED sync" "$KIT/skills/sync-rules/SKILL.md" \
  && ok "sync-rules skill runs the preflight and stops on REFUSED" || bad "sync-rules skill missing preflight step"

echo "== patch-alembic"
mkdir -p "$P/migrations"; printf 'from alembic import context\r\nconfig = context.config\r\n' > "$P/migrations/env.py"
"$PY" "$SCAFFOLD" patch-alembic --target "$P" >/dev/null && grep -q DATABASE_URL "$P/migrations/env.py" && ok "env.py reads DATABASE_URL" || bad "patch"
[[ -z $(has_cr "$P/migrations/env.py") ]] && ok "patched env.py uses LF" || bad "patched env.py has CRLF"
"$PY" "$SCAFFOLD" patch-alembic --target "$P" | grep -q SAME && ok "patch is idempotent" || bad "idempotent"

echo; echo "Passed: $pass  Failed: $fail"
[[ $fail == 0 ]]
