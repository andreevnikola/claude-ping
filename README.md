# claude-ping

Tells you when a Claude Code session needs you (question, approval) or finishes a long task.
Runs from hooks in `~/.claude/settings.json`, locally, without using any tokens.

An event counts if your last prompt was over 60 s ago (question) or 10 min ago (done). Then,
unless you open that session first:

| | question | done |
|---|---|---|
| buddy appears | after 10 s | after 50 s |
| sound plays | after 30 s | after 2 min |

    claude-ping status | on | off | test | buddy | mode both|buddy|sound | uninstall

- `./install.sh` builds the buddy and installs everything. Needs Xcode or its command line tools.
- `python3 tests/run.py` runs the tests in a temporary folder. `build/claude-buddy --selftest` checks the spring.
- Any value in `DEFAULTS` (top of `claude-ping`) can be overridden in `~/.claude-ping/config.json`.

Relies on two undocumented parts of the Claude app: the `claude://code/continue?session=` link and
`lastFocusedAt` in its session records. Without them, a click may not reach the chat, and any
Claude window in front counts as looking.
