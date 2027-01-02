# Hooks

This repo is the `ai` plugin, so `hooks/hooks.json` here is the plugin's hook
file. Claude Code runs it in every session where `ai@ai` is enabled.

| Hook | Event | What it does |
|---|---|---|
| `plugin-scout-due.sh` | `SessionStart` (startup) | Prints one line when a repo's last `choose-plugins` run is 7+ days old (`PLUGIN_SCOUT_DAYS`) and the repo has new commits or a marketplace has refreshed since. In a git repo that was never scanned, it suggests a first run once, remembered in `~/.claude/plugin-scout/nudged.txt`. Prints nothing otherwise, and always nothing inside `claude plugin eval` (`CLAUDE_CODE_EVAL_CONFINED` is set). |
| `agent-clis-due.sh` | `SessionStart` (startup) | Prints one line when an agent CLI needs attention: the installed `codex` or `agy` version differs from the `verified-version` in its skill, or a newer `codex` release exists. The newest versions come from `~/.claude/agent-clis/latest.json`, which `agent-clis-fetch.sh` refreshes in the background when it is 7+ days old (`AGENT_CLIS_DAYS`). Prints nothing otherwise, and always nothing inside `claude plugin eval`. |
| `session-rules.sh` | `SessionStart` (startup, clear, compact) | Gives Claude the always-on rules: factuality, a web search for the best solution before a recommendation, the checks before a branch is finished, and the outside check: when to ask for a route (`ai:get-second-opinion` or none), and which one to recommend. In a repo with a `.gflow/` or `.sflow/` folder, also says that gflow or sflow makes the work branch first. This hook always prints, about 700 tokens, because Claude can fix a security bug without loading a skill that could start the rule. |
| `superpowers-git.sh` | `PreToolUse` (`Skill`, `EnterWorktree`) | In a repo with a `.gflow/` or `.sflow/` folder, denies the two Superpowers git skills (`using-git-worktrees`, `finishing-a-development-branch`) and a new worktree through `EnterWorktree`. The reason tells Claude the gflow or sflow way. Prints nothing in other repos. |
| `flow-guard.py` | `PreToolUse` (`Bash`) | In the same repos, denies raw `git`, `gh` and `az` commands that create, merge, tag or delete branches or open pull requests. Also denies `gh api` calls that merge a pull request or create a tag or a release, see [Calls through gh api](#calls-through-gh-api). Asks the user when the command has `GFLOW_BYPASS=1` or `SFLOW_BYPASS=1`, or runs in a folder named by a variable. It reads the command line only, not the scripts that a command starts. A gflow repo can switch on one exception, see [Allow squash merges](#allow-squash-merges). |

The other hooks in `~/.claude/settings.json` belong to other apps:

- `~/.pulser/hooks/pulser-hook.sh` — see [../integrations/pulser.md](../integrations/pulser.md)
- `~/.pixel-agents/hooks/claude-hook.js` — not tracked, by choice

## Calls through gh api

`flow-guard.py` blocks these `gh api` calls in a gflow or sflow repo:

| Action | Call |
|---|---|
| Merge a pull request | `PUT` on `.../pulls/<number>/merge` |
| Automatic merge in a cloud session | `PUT` on `.../pulls/<number>/ccr/auto_merge` |
| Merge through GraphQL | `graphql` with `mergePullRequest` or `enablePullRequestAutoMerge` anywhere on the command line |
| Create a tag | `POST` on `.../git/tags`, or on `.../git/refs` with `ref=refs/tags/...` or with a ref that the command does not show |
| Create a release | `POST` on `.../releases` |

Other calls stay silent, such as reading, `POST` on `.../pulls`, comments,
labels, issues and review threads. The guard does not see an address or a
GraphQL query that comes from a file or from a variable it cannot fill in.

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

The switch also lets the two `PUT` calls from [Calls through gh
api](#calls-through-gh-api) through, when the command itself says
`merge_method=squash`. The last three rules above count here too, with one
difference: a variable that the same command sets to a plain value is fine in the
address and in other fields, such as `sha=$S`. `--input`, `--hostname` and any
other merge method stay blocked. So does a command without `merge_method`, because
GitHub then makes a merge commit. The switch never allows a merge through GraphQL.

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
