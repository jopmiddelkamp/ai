# ai

My private config for AI coding agents. This repo is the source of truth. My
machine is a copy of it.

## First use on a new machine

```bash
git clone git@github.com:jopmiddelkamp/ai.git ~/Projects/prive/ai
cd ~/Projects/prive/ai

# 1. Turn on the secret guard.
git config core.hooksPath .githooks

# 2. Install the plugin. It delivers skills/, output-styles/ and hooks/.
claude plugin marketplace add jopmiddelkamp/ai
claude plugin install ai@ai

# 3. Create the secrets file. Git never sees it.
touch ~/.claude/mcp.env
chmod 600 ~/.claude/mcp.env

# 4. Fill it in, then check and apply.
bash scripts/apply-mcp.sh --dry-run
bash scripts/apply-mcp.sh
```

**Step 4 needs you to edit `~/.claude/mcp.env` by hand first.** The table in
[mcp/README.md](mcp/README.md) says where each of the six values comes from.
`--dry-run` prints `MISSING` for anything you have not filled in yet.

## Daily use

| I want to | Do this |
|---|---|
| use somebody else's skill | install it as a plugin and add it to [settings/plugins.md](settings/plugins.md) |
| change a skill | edit `skills/<name>/SKILL.md`, commit, push, then see below |

## Changing a skill

Claude Code loads the skills and the output style from the plugin, not from
this folder. The plugin is this repo on GitHub. So a skill or style change goes
live in three steps:

```bash
git commit -am "feat: ..." && git push
claude plugin marketplace update ai && claude plugin update ai@ai
# then restart Claude Code
```

The marketplace has `autoUpdate` on, so a restart alone usually picks the
change up too. The always-on rules in
[hooks/session-rules.sh](hooks/session-rules.sh) go live the same way.

## Commands

```bash
bash scripts/apply-mcp.sh    # write the MCP servers into ~/.claude.json
bash scripts/check-drift.sh  # what differs between repo and machine
bash scripts/check-secrets.sh  # is anything leaking
bash scripts/tests/run.sh    # run every test
bash scripts/web-prefs.sh    # copy the output style for claude.ai
bash scripts/eval-with-plugins.sh 'prcs-*' humanizer@humanizer -- --runs 3  # evals that need another plugin
claude plugin eval . --case 'best-*' --allow-tools WebSearch WebFetch  # evals of the web search rule
```

## Outside models and Matt Pocock's skills

The [mattpocock-skills](https://github.com/mattpocock/skills) plugin holds the base workflow: design, spec, tickets, build and review. This plugin adds two things to it.

- **An outside check.** Before a design is approved, and before a change to security, money, keys or data migrations, Claude asks which check you want. You pick `ai:get-second-opinion` (one check by one model: Codex by default, or Gemini, or Claude in a fresh session) or none.
- **Your own git flow.** In a repo with a `.gflow/` or `.sflow/` folder, hooks block raw branch commands and new worktrees made outside gflow or sflow. They also block the git steps of the Superpowers plugin, for when you turn it on. gflow or sflow makes, merges and finishes every branch.

A scheduled task runs [check-matt-overlap](skills/check-matt-overlap/SKILL.md) every month. It compares both plugins, puts small fixes on a local branch, and proposes the rest.

The `ai:get-second-opinion` skill also works without that plugin. It calls the model through [ask.sh](skills/get-second-opinion/ask.sh), which sends only the named files and stops on a possible secret.

## Claude web

claude.ai on the web cannot load this plugin. If you use it, copy the output
style into the instructions in the claude.ai settings:

1. Run `bash scripts/web-prefs.sh`. It copies the body of
   [output-styles/plain-and-exact.md](output-styles/plain-and-exact.md) to the
   clipboard.
2. Open the settings on claude.ai and paste the text into the instructions
   field. Replace the old text.

Repeat this after every change to the output style.

## What is here

| Folder | What |
|---|---|
| [.claude-plugin/](.claude-plugin/) | the plugin and marketplace manifests; the plugin is named `ai` |
| [skills/](skills/) | my own skills, delivered by the plugin; [docs/claude-inventory.md](docs/claude-inventory.md) lists them |
| [output-styles/](output-styles/) | the plain-and-exact style, delivered by the plugin as `ai:plain-and-exact` |
| [mcp/](mcp/) | 7 MCP servers, no secrets |
| [integrations/](integrations/) | notes on 8 third-party tools |
| [settings/](settings/) | reference copies of settings and plugins |
| [hooks/](hooks/) | the plugin's hooks, with the always-on rules in `session-rules.sh`; [hooks/README.md](hooks/README.md) lists them |
| [scripts/](scripts/) | apply, check, copy |
| [docs/](docs/) | the inventory |

## Rules

1. No secret ever enters this repo. Use `${VAR}` and `~/.claude/mcp.env`.
2. Never copy a skill out of somebody else's repo. Install it as a plugin and
   list it in [settings/plugins.md](settings/plugins.md).

[AGENTS.md](AGENTS.md) says the same thing for an agent.
