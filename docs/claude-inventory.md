# Claude setup inventory

What was custom on this machine on 2026-09-01, and where each item now lives.

## Skills

Claude Code loads these through the `ai@ai` plugin, which is this repo. They
are not symlinked into `~/.claude/skills`.

| Name | Source | In repo |
|---|---|---|
| `explain-terms` | own | yes, `skills/explain-terms` |
| `explain-with-video` | own | yes, `skills/explain-with-video` |
| `write-review-comment` | own | yes, `skills/write-review-comment` |
| `research-with-sources` | own | yes, `skills/research-with-sources` |
| `coach-business` | own | yes, `skills/coach-business` |
| `audit-agent-setup` | own | yes, `skills/audit-agent-setup` |
| `check-compliance` | own | yes, `skills/check-compliance` |
| `deepen-prompt` | own | yes, `skills/deepen-prompt` |
| `secure-code` | own | yes, `skills/secure-code` |
| `choose-plugins` | own | yes, `skills/choose-plugins` |
| `address-review-comments` | own | yes, `skills/address-review-comments` |
| `reply-to-review-comments` | own | yes, `skills/reply-to-review-comments` |
| `write-readable-code` | own | yes, `skills/write-readable-code` |
| `get-second-opinion` | own | yes, `skills/get-second-opinion` |
| `run-codex-cli` | own | yes, `skills/run-codex-cli` |
| `run-antigravity-cli` | own | yes, `skills/run-antigravity-cli` |
| `update-agent-clis` | own | yes, `skills/update-agent-clis` |
| `check-matt-overlap` | own | yes, `skills/check-matt-overlap` |

Removed on 2026-09-10: `sync-upstream` and `sync-mcp` (nothing is copied from
other repos any more; other people's skills are plugins) and
`skill-sync-reminder` (the skills now ship as the `ai@ai` plugin).

Removed on 2026-10-07: `config-capture`.

Removed on 2026-12-27: `reach-plan-consensus` (`get-second-opinion` is now the
only outside check).

Removed on 2026-12-29: `keep-code-simple` (Claude Code's built-in `/simplify`
replaces it).

Removed on 2026-12-30, because `mattpocock-skills` covers them:
`design-classes` (`codebase-design`), `handle-duplicate-logic` (`code-review`),
`interview-for-task-brief` (`grilling`), `teach-topic` (`/teach`),
`simplify-last-answer` (`/wait-what`), `complete-pull-request` with its hook
`pr-created.sh` (`pr`) and `compare-code-approaches` (`codebase-design`).

Replaced on 2026-12-30: `find-best-solution` is now a short always-on rule in
`hooks/session-rules.sh`.

## Output styles

| Name | File | In repo |
|---|---|---|
| `plain-and-exact` (named `ELI5-readable` until 2026-10-07, then `eli5` until 2026-12-24) | was `~/.claude/output-styles/ELI5.md` | yes, `output-styles/plain-and-exact.md`; the `ai@ai` plugin loads it as `ai:plain-and-exact` |

## Slash commands

None. `commands/bro.md` was removed on 2026-10-07. The
`/wait-what` skill from `mattpocock-skills` replaces it.

## MCP servers

| Key | Transport | Secret | In repo |
|---|---|---|---|
| `pencil` | stdio, app bundle | no | yes |
| `moneybird-middelkamp-development` | http | yes | yes, as `${VAR}` |
| `moneybird-holding-42` | http | yes | yes, as `${VAR}` |
| `trello` | stdio, node | yes | yes, as `${VAR}` |
| `vercel-private` | http, OAuth | no | yes |
| `gbrain` | http | yes | yes, as `${VAR}` |
| `wispr-flow` | http, OAuth | no | yes |

Five MCP connectors still need an interactive login: Google Calendar, Google
Drive, Sentry, Slack, and Wispr Flow. Authorise them with `/mcp` in an
interactive session, or in the claude.ai connector settings.

## Scripts in `~/.claude`

| File | What it does | In repo |
|---|---|---|
| `statusline-command.sh` | status line styled after the robbyrussell zsh theme | yes, copy in `settings/machine/` |
| `shell-init.sh` | loads `.zshrc` and `.zprofile` into the bash tool | yes, copy in `settings/machine/` |

No script installs these two. `settings/claude-settings.json` points at them by
absolute path, so a rebuild copies them from `settings/machine/` into
`~/.claude/` by hand and runs `chmod +x` on the status line.

## Hooks

Every hook belongs to another app. See `hooks/README.md`.

| Owner | Script | Events |
|---|---|---|
| Pulser | `~/.pulser/hooks/pulser-hook.sh` | 7 |
| Pixel Agents | `~/.pixel-agents/hooks/claude-hook.js` | 12 |

## Plugins

7 marketplaces, 19 enabled plugins. Listed in `settings/plugins.md`. One of
them, `ai@ai`, is this repo.

## Excluded on purpose

| Item | Reason |
|---|---|
| `~/.claude/plugins/` cache | Claude Code downloads it |
| `~/.claude/projects/`, `sessions/`, `history.jsonl` | session data, not config |
| `~/.claude/backups/`, `file-history/`, `shell-snapshots/` | machine state |
| Third-party hooks | owned by Pulser and Pixel Agents |
| Every token | secrets never reach GitHub |

## Refreshing this document

Update the tables by hand when the machine gets new content.
