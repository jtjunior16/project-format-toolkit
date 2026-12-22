#!/usr/bin/env python3
"""Plugin SessionStart hook: print the cross-project lessons index into Claude's context.

Lessons live outside every repo, in ~/.claude/lessons/ (universal-rules §4). This hook ships
with the plugin, so it runs in every project where the plugin is enabled, scaffolded or not.
It prints nothing if the index is missing or empty, and it never fails the session.
CLAUDE_LESSONS_DIR overrides the folder (the selftest uses it).
"""

from __future__ import annotations

import os
import sys
from pathlib import Path

MAX_LINES = 60  # index lines shown per session; past this, warn instead of growing the context


def lessons_dir() -> Path:
    override = os.environ.get("CLAUDE_LESSONS_DIR")
    return Path(override) if override else Path.home() / ".claude" / "lessons"


def main() -> None:
    folder = lessons_dir()
    try:
        text = (folder / "INDEX.md").read_text(encoding="utf-8", errors="replace")
    except OSError:
        return
    lines = [ln.rstrip() for ln in text.splitlines() if ln.strip()]
    entries = [ln for ln in lines if ln.lstrip().startswith(("-", "*"))]
    if not entries:
        return
    shown = lines[:MAX_LINES]
    out = [
        f"Cross-project lessons ({folder.as_posix()}/). "
        "Read a topic file only when the task touches it.",
        "Fix or delete any lesson you find wrong or outdated. "
        "Add new ones at the PR step (universal-rules §4).",
        "",
        *shown,
    ]
    hidden = len(lines) - len(shown)
    if hidden > 0:
        out += [
            "",
            f"⚠️ INDEX.md has {len(lines)} lines; {hidden} not shown (limit {MAX_LINES}). "
            "Merge or prune lessons to bring it under the limit.",
        ]
    sys.stdout.reconfigure(encoding="utf-8")
    print("\n".join(out))


if __name__ == "__main__":
    try:
        main()
    except Exception:
        pass  # a broken index must never break a session
    sys.exit(0)
