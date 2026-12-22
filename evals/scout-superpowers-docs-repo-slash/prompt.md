---
max_turns: 8
allowed_tools: [Skill]
tags: [choose-plugins, slash]
---

/ai:choose-plugins Which plugins should I enable for this repo? I keep every plugin disabled in ~/.claude/settings.json and enable them per repo. Here is what I collected.

Scan output:

```
# Installed plugins

| plugin | user | skills | agents | commands | mcp | hooks | lsp | desc-chars |
|---|---|---|---|---|---|---|---|---|
| code-simplifier@claude-plugins-official | false | 0 | 1 | 0 | - | - | - | 310 |
| sentry@claude-plugins-official | false | 9 | 0 | 0 | sentry | - | - | 2100 |
| superpowers@claude-plugins-official | false | 14 | 1 | 3 | - | SessionStart | - | 4200 |
| superpowers@superpowers-marketplace | false | 14 | 1 | 3 | - | SessionStart | - | 4200 |

# This project's settings

.claude/settings.json: missing
.claude/settings.local.json: missing

# Usage in the last 30 sessions

No plugin components called.
```

Repo facts: git ls-files shows only .md, .png and .pdf files: meeting notes and a handbook. There are no manifests, no scripts and no source code.
