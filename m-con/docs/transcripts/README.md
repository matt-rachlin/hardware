# transcripts

Conversations with the AI that shaped this repository, rendered from Claude Code session files so the context travels with the code. One file per session, `YYYY-MM-DD-<slug>.md`, made with:

```bash
python3 tools/transcript.py ~/.claude/projects/<project>/<session>.jsonl --title "..." > docs/transcripts/YYYY-MM-DD-<slug>.md
```

The render keeps the user's messages, Claude's replies and one line per tool call; tool output and private reasoning are left out. Decisions that came out of a session live in `../decisions.md`; the transcript is the record of how they were reached.

generated_by: claude-fable-5-1
