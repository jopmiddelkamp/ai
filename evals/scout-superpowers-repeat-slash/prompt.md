---
max_turns: 8
allowed_tools: [Skill]
tags: [choose-plugins, slash]
---

/ai:choose-plugins Which plugins should I enable for this repo? I keep every plugin disabled in ~/.claude/settings.json and enable them per repo. Here is what I collected.

Scan output:

```
# Since the last run

Last run: 2026-12-10. No new commits, no changed dependency files, no new file types, no new plugins.
Recorded stack: Go (go.mod), Sentry (sentry-go in go.mod).
Recorded enabled: sentry@claude-plugins-official
Recorded declined: superpowers@claude-plugins-official (heavy, no use in the sessions)
NOTHING NEW

# Installed plugins

| plugin | user | skills | agents | commands | mcp | hooks | lsp | desc-chars |
|---|---|---|---|---|---|---|---|---|
| code-simplifier@claude-plugins-official | false | 0 | 1 | 0 | - | - | - | 310 |
| mattpocock-skills@claude-plugins-official | true | 27 | 0 | 0 | - | - | - | 2600 |
| sentry@claude-plugins-official | false | 9 | 0 | 0 | sentry | - | - | 2100 |
| superpowers@claude-plugins-official | false | 14 | 1 | 3 | - | SessionStart | - | 4200 |
| superpowers@superpowers-marketplace | false | 14 | 1 | 3 | - | SessionStart | - | 4200 |

# This project's settings

.claude/settings.json: missing
.claude/settings.local.json: {"enabledPlugins": {"sentry@claude-plugins-official": true}}

# Usage in the last 30 sessions

No plugin components called.
```
