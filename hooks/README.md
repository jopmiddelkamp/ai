# Hooks

This repo is the `ai` plugin, so `hooks/hooks.json` here is the plugin's hook
file. Claude Code runs it in every session where `ai@ai` is enabled.

| Hook | Event | What it does |
|---|---|---|
| `plugin-scout-due.sh` | `SessionStart` (startup) | Prints one line when a repo's last `choose-plugins` run is 7+ days old (`PLUGIN_SCOUT_DAYS`) and the repo has new commits or a marketplace has refreshed since. In a git repo that was never scanned, it suggests a first run once, remembered in `~/.claude/plugin-scout/nudged.txt`. Prints nothing otherwise, and always nothing inside `claude plugin eval` (`CLAUDE_CODE_EVAL_CONFINED` is set). |
| `agent-clis-due.sh` | `SessionStart` (startup) | Prints one line when an agent CLI needs attention: the installed `codex` or `agy` version differs from the `verified-version` in its skill, or a newer `codex` release exists. The newest versions come from `~/.claude/agent-clis/latest.json`, which `agent-clis-fetch.sh` refreshes in the background when it is 7+ days old (`AGENT_CLIS_DAYS`). Prints nothing otherwise, and always nothing inside `claude plugin eval`. |
| `pr-created.sh` | `PostToolUse` (`Bash`, `mcp__.*`) | When a call opened a pull request (`gh pr create`, `gflow`/`sflow`/`bflow` `finish`/`bump`/`sync`, `az repos pr create`, or an MCP create-pull-request tool) and its output holds a PR URL, tells Claude to run the `complete-pull-request` skill on it. Prints nothing for every other call. |
| `session-rules.sh` | `SessionStart` (startup, clear, compact) | Gives Claude the always-on rules: factuality, the checks before a branch is finished, and the outside check: when to ask for a route (`ai:get-second-opinion` or none), and which one to recommend. In a repo with a `.gflow/` or `.sflow/` folder, also says that gflow or sflow makes the work branch first. This hook always prints, about 700 tokens, because Claude can fix a security bug without loading a skill that could start the rule. |
| `superpowers-git.sh` | `PreToolUse` (`Skill`, `EnterWorktree`) | In a repo with a `.gflow/` or `.sflow/` folder, denies the two Superpowers git skills (`using-git-worktrees`, `finishing-a-development-branch`) and a new worktree through `EnterWorktree`. The reason tells Claude the gflow or sflow way. Prints nothing in other repos. |
| `flow-guard.py` | `PreToolUse` (`Bash`) | In the same repos, denies raw `git`, `gh` and `az` commands that create, merge, tag or delete branches or open pull requests. Asks the user when the command has `GFLOW_BYPASS=1` or `SFLOW_BYPASS=1`, or runs in a folder named by a variable. It reads the command line only, not the scripts that a command starts. A gflow repo can switch on one exception, see [Allow squash merges](#allow-squash-merges). |

The other hooks in `~/.claude/settings.json` belong to other apps:

- `~/.pulser/hooks/pulser-hook.sh` — see [../integrations/pulser.md](../integrations/pulser.md)
- `~/.pixel-agents/hooks/claude-hook.js` — not tracked, by choice

## Allow squash merges

`flow-guard.py` can let `gh pr merge <number> --squash` through. Add this line to
the committed `.gflow/config` of the repo. Off is the default:

```
guard-allow-squash-merge=true
```

gflow ignores this key. The guard ignores it in `.gflow/config.local`, in
`~/.gflow/config` and in sflow repos. The guard then prints nothing, so the
normal permission flow decides. All of these must be true:

- The command has `--squash` or `-s`, and one pull request number.
- The other options are only `--auto`, `--disable-auto`, `--delete-branch`
  (`-d`), or the ones for the commit text, the author email and
  `--match-head-commit`. So `--admin`, `--merge`, `--rebase`, `--repo` and a pull
  request URL stay blocked.
- The command is written out: no variables in it, and not inside `bash -c`,
  `env`, `xargs` or another wrapper.
- The guard knows the folder. `pushd`, `cd -`, and variables such as `GH_REPO`
  switch the exception off.
- The line holds no other command that the guard blocks, also no second merge.

In all other cases the guard decides as if the switch is off. `git merge` stays
blocked.

## Adding a hook

1. Write the script here, for example `hooks/my-hook.sh`, and make it
   executable: `chmod +x hooks/my-hook.sh`.
2. Add it to `hooks/hooks.json`, with the command
   `bash "${CLAUDE_PLUGIN_ROOT}/hooks/my-hook.sh"`.
3. Keep `SessionStart` and `UserPromptSubmit` hooks silent by default: what
   they print goes into the context of every session. `session-rules.sh` is the one
   exception.
