#!/usr/bin/env python3
# /// script
# requires-python = ">=3.11"
# dependencies = []
# ///
"""Render a Claude Code session file (~/.claude/projects/<project>/<session>.jsonl) as a Markdown transcript.

Keeps what a reader needs to follow the work: the user's messages (typed, sent while Claude was busy, or run in
the terminal), Claude's replies, and one line per tool call. Drops tool output, thinking and bookkeeping records.

    python3 tools/transcript.py SESSION.jsonl [--title "..."] > docs/transcripts/YYYY-MM-DD-slug.md

generated_by: claude-fable-5-1 (D-61)
"""
from __future__ import annotations

import argparse
import html
import json
import re
import sys
from datetime import datetime, timezone


def load(path: str) -> list[dict]:
    records = []
    with open(path, encoding="utf-8") as fh:
        for line in fh:
            line = line.strip()
            if not line:
                continue
            try:
                records.append(json.loads(line))
            except json.JSONDecodeError:
                continue
    return records


def stamp(ts: str | None) -> str:
    if not ts:
        return ""
    try:
        return datetime.fromisoformat(ts.replace("Z", "+00:00")).astimezone(timezone.utc).strftime("%H:%M UTC")
    except ValueError:
        return ts


TERMINAL = re.compile(r"<bash-input>(.*?)</bash-input>(?:<bash-stdout>(.*?)</bash-stdout>)?(?:<bash-stderr>(.*?)</bash-stderr>)?", re.S)


def render_user_text(text: str) -> str:
    """A prompt typed in chat, or a command the user ran in the terminal pane."""
    m = TERMINAL.search(text)
    if not m:
        # anything the harness wrapped in tags is not the user's words
        return re.sub(r"<system-reminder>.*?</system-reminder>", "", text, flags=re.S).strip()
    cmd, out, err = (html.unescape(x or "").strip() for x in m.groups())
    parts = [f"Ran in the terminal:\n\n```bash\n{cmd}\n```"]
    if out:
        parts.append(f"Output:\n\n```\n{out}\n```")
    if err:
        parts.append(f"Errors:\n\n```\n{err}\n```")
    return "\n\n".join(parts)


def demote(text: str) -> str:
    """Headings inside a message move one level down, so the speaker headings remain the outline."""
    out, fenced = [], False
    for line in text.splitlines():
        if line.startswith("```"):
            fenced = not fenced
        if not fenced and re.match(r"^#{1,5} ", line):
            line = "#" + line
        out.append(line)
    return "\n".join(out)


def tool_line(block: dict) -> str:
    name = block.get("name", "tool")
    inp = block.get("input") or {}
    what = inp.get("description") or inp.get("file_path") or inp.get("path") or inp.get("query") or inp.get("url") or ""
    if not what and name == "Bash":
        what = (inp.get("command") or "").splitlines()[0][:100]
    return f"*Tool: {name}* {what}".rstrip()


def main() -> int:
    ap = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    ap.add_argument("session", help="path to the session .jsonl")
    ap.add_argument("--title", default="Session transcript")
    ap.add_argument("--no-tools", action="store_true", help="leave out the one-line tool call notes")
    args = ap.parse_args()

    records = load(args.session)
    if not records:
        print("no records", file=sys.stderr)
        return 1

    # Typed prompts first: the queue records that precede them carry the same text and must not count twice.
    prompts: set[str] = set()
    for r in records:
        msg = r.get("message") if isinstance(r.get("message"), dict) else None
        if r.get("type") == "user" and msg:
            content = msg.get("content")
            if isinstance(content, str):
                prompts.add(content.strip())
            elif isinstance(content, list):
                prompts.update(b["text"].strip() for b in content if b.get("type") == "text")

    events: list[tuple[str, str, str]] = []  # (timestamp, kind, text)
    models: set[str] = set()
    session_id = ""
    seen_interjections: set[str] = set()
    for r in records:
        session_id = session_id or r.get("sessionId", "")
        t = r.get("type")
        msg = r.get("message") if isinstance(r.get("message"), dict) else None
        if t == "user" and msg:
            content = msg.get("content")
            if isinstance(content, str):
                events.append((r.get("timestamp", ""), "user", render_user_text(content)))
            elif isinstance(content, list):
                for b in content:
                    if b.get("type") == "text":
                        events.append((r.get("timestamp", ""), "user", render_user_text(b["text"])))
        elif t == "assistant" and msg:
            if msg.get("model"):
                models.add(msg["model"])
            for b in msg.get("content") or []:
                if b.get("type") == "text" and b.get("text", "").strip():
                    events.append((r.get("timestamp", ""), "assistant", b["text"].strip()))
                elif b.get("type") == "tool_use" and not args.no_tools:
                    events.append((r.get("timestamp", ""), "tool", tool_line(b)))
        elif t == "queue-operation" and r.get("operation") == "enqueue":
            # a message the user sent while Claude was still working on the previous one
            content = (r.get("content") or "").strip()
            if content.startswith("<") and not content.startswith("<bash-input>"):
                continue  # harness notifications (task results and the like), not the user's words
            if content and content not in prompts and content not in seen_interjections:
                seen_interjections.add(content)
                events.append((r.get("timestamp", ""), "user-interject", render_user_text(content)))

    events.sort(key=lambda e: e[0])

    first = next((e[0] for e in events if e[0]), "")
    day = first[:10] if first else "unknown date"
    print("---")
    print(f"title: {args.title}")
    print(f"date: {day}")
    print(f"session: {session_id}")
    print(f"generated_by: {', '.join(sorted(models)) or 'unknown'}")
    print("rendered_by: tools/transcript.py")
    print("---")
    print()
    print(f"# {args.title}")
    print()
    print(f"Conversation of {day}, times in UTC. Tool output and Claude's private reasoning are left out; each tool call is one italic line.")
    print()
    last_kind = None
    for ts, kind, text in events:
        if kind == "tool":
            if last_kind != "tool":
                print()
            print(f"- {text}")
        else:
            who = {"user": "User", "user-interject": "User, sent while Claude was working", "assistant": "Claude"}[kind]
            print()
            print(f"## {who} · {stamp(ts)}")
            print()
            print(demote(text))
        last_kind = kind
    return 0


if __name__ == "__main__":
    sys.exit(main())
