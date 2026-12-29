# ai

My private config for AI coding agents. This repo is the source of truth. My
machine is a copy of it.

## First use on a new machine

```bash
git clone git@github.com:jopmiddelkamp/ai.git ~/Projects/prive/ai
cd ~/Projects/prive/ai

# 1. Turn on the secret guard.
git config core.hooksPath .githooks

# 2. See what installing would do. On a machine that already has a real
#    ~/.claude/CLAUDE.md, this prints "blocked" and exits 1. That is expected.
bash scripts/install.sh --dry-run

# 3. Install. Add --force when step 2 reported "blocked": it moves the
#    original into ~/.claude/.backup-<timestamp>/ before replacing it.
bash scripts/install.sh --force

# 4. Install the skills and the output style. This repo is a Claude Code
#    plugin; the plugin delivers skills/ and output-styles/. install.sh does
#    not link them.
claude plugin marketplace add jopmiddelkamp/ai
claude plugin install ai@ai

# 5. Create the secrets file. Git never sees it.
touch ~/.claude/mcp.env
chmod 600 ~/.claude/mcp.env

# 6. Fill it in, then check and apply.
bash scripts/apply-mcp.sh --dry-run
bash scripts/apply-mcp.sh
```

**Step 6 needs you to edit `~/.claude/mcp.env` by hand first.** The table in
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
change up too. The memory file is a symlink, so it changes live.

## Commands

```bash
bash scripts/install.sh      # link memory into ~/.claude
bash scripts/apply-mcp.sh    # write the MCP servers into ~/.claude.json
bash scripts/check-drift.sh  # what differs between repo and machine
bash scripts/check-secrets.sh  # is anything leaking
bash scripts/tests/run.sh    # run every test
bash scripts/web-prefs.sh    # copy the output style for claude.ai
bash scripts/eval-with-plugins.sh 'prcs-*' humanizer@humanizer -- --runs 3  # evals that need another plugin
```

## Outside models and Superpowers

The [Superpowers](https://github.com/obra/superpowers) plugin controls the work: design, plan, build and review. This plugin adds two things to it.

- **An outside check.** Before a design is approved, and before a change to security, money, keys or data migrations, Claude asks which check you want. You pick `ai:get-second-opinion` (one check by one model: Codex by default, or Gemini, or Claude in a fresh session) or none.
- **Your own git flow.** In a repo with a `.gflow/` or `.sflow/` folder, hooks block the Superpowers git steps and raw branch commands. gflow or sflow makes, merges and finishes every branch.

The skill also works without Superpowers. It calls the model through [ask.sh](skills/get-second-opinion/ask.sh), which sends only the named files and stops on a possible secret.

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
| [memory/](memory/) | the always-on rules, linked to `~/.claude/CLAUDE.md` |
| [mcp/](mcp/) | 7 MCP servers, no secrets |
| [integrations/](integrations/) | notes on 8 third-party tools |
| [settings/](settings/) | reference copies of settings and plugins |
| [hooks/](hooks/) | the plugin's hooks; [hooks/README.md](hooks/README.md) lists them |
| [scripts/](scripts/) | install, apply, check |
| [docs/](docs/) | the inventory |

## Rules

1. No secret ever enters this repo. Use `${VAR}` and `~/.claude/mcp.env`.
2. Never copy a skill out of somebody else's repo. Install it as a plugin and
   list it in [settings/plugins.md](settings/plugins.md).

[AGENTS.md](AGENTS.md) says the same thing for an agent.
