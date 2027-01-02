#!/usr/bin/env python3
"""Claude Code PreToolUse hook for Bash: in a repository that uses gflow or sflow, block raw
git/gh/az commands that create, merge, tag or delete branches. Those go through the flow tool.

A gflow repository is a git work tree whose top level has a `.gflow/` directory; sflow has `.sflow/`.
The check is per command: `cd <dir>` and `git -C <dir>` decide which repository a command runs in.

Decision:
- no flow repository, or no lifecycle command       -> no output (normal permission flow)
- lifecycle command                                 -> deny, with the flow alternative
- lifecycle command with GFLOW_BYPASS=1 or SFLOW_BYPASS=1 -> ask the user to confirm
- lifecycle command in a folder named by a variable -> ask, because the repository is unknown.
  A variable that the same command sets to a plain value is filled in. From outside a flow
  repository an unknown folder stays silent, or every normal repository would get questions.
- `gh pr merge <number> --squash` in a gflow repository with `guard-allow-squash-merge=true` in
  `.gflow/config` -> no output, when it is the only lifecycle command on the line.
  `is_plain_squash_merge` holds the accepted form. Every other form gets the decisions above.

`gh api` counts as a lifecycle command when it does one of these:
- PUT on `.../pulls/<number>/merge` or `.../pulls/<number>/ccr/auto_merge` (the automatic merge of a
  cloud session). `is_api_squash_merge` holds the form that the squash merge switch accepts.
- `graphql` with `mergePullRequest` or `enablePullRequestAutoMerge`. The switch never allows this.
- POST on `.../git/tags`, or on `.../git/refs` unless the command shows a ref that is not a tag.
- POST on `.../releases`.

It allows `git branch -d`: a merged work branch stays behind locally after `gflow finish`.
"""
import io
import json
import os
import re
import shlex
import sys
from typing import NamedTuple

FLOWS = ("gflow", "sflow")
SEPARATOR_CHARACTERS = ";&|()\n"
SHELL_KEYWORDS = {"if", "then", "elif", "else", "while", "until", "do", "{", "!"}
WRAPPERS = {"command", "exec", "time", "nohup", "xargs", "env", "sudo"}
GIT_OPTIONS_WITH_VALUE = {"-C", "-c", "--git-dir", "--work-tree", "--namespace", "--exec-path"}
SHELLS = {"bash", "sh", "zsh"}

TAG_READ_FLAGS = ("-l", "--list", "-n", "--contains", "--no-contains", "--sort", "--points-at",
                  "--merged", "--no-merged", "-v", "--verify", "--format", "--column", "-i")
BRANCH_READ_FLAGS = ("-l", "--list", "-a", "--all", "-r", "--remotes", "-v", "-vv", "--verbose",
                     "--show-current", "--contains", "--no-contains", "--merged", "--no-merged",
                     "--points-at", "--format", "--sort", "--column")
BRANCH_SETTING_FLAGS = ("-u", "--set-upstream-to", "--unset-upstream", "--edit-description")
BRANCH_LOCAL_DELETE_FLAGS = ("-d", "-D", "--delete")
BRANCH_OPTIONS_WITH_VALUE = ("-u", "--set-upstream-to", "--sort", "--format", "--contains",
                             "--no-contains", "--merged", "--no-merged", "--points-at")

# gflow ignores keys it does not know in this file, except keys that start with `hook-`.
SQUASH_MERGE_SWITCH = "guard-allow-squash-merge"
MERGE_OPTIONS_WITH_VALUE = {"-t", "--subject", "-b", "--body", "-F", "--body-file",
                            "-A", "--author-email", "--match-head-commit"}
MERGE_FLAGS = {"--auto", "--disable-auto", "--delete-branch", "-d"}
API_FIELD_OPTIONS = {"-f", "--raw-field", "-F", "--field"}
API_METHOD_OPTIONS = {"-X", "--method"}
API_OPTIONS_WITH_VALUE = API_FIELD_OPTIONS | API_METHOD_OPTIONS | {
    "--input", "--hostname", "-H", "--header", "-q", "--jq", "-t", "--template", "-p", "--preview", "--cache"}
# `--input` hides the merge method, and `--hostname` names another server.
API_SQUASH_MERGE_OPTIONS = (API_OPTIONS_WITH_VALUE - {"--input", "--hostname"}) | {
    "-i", "--include", "--silent", "--verbose"}
API_MERGE_PATH = re.compile(r"(^|/)pulls/[^/]+/(merge|ccr/auto_merge)$")
GRAPHQL_MERGE = re.compile(r"\b(mergePullRequest|enablePullRequestAutoMerge)\b")
# These variables make gh or git use another repository than the folder shows.
REPOSITORY_VARIABLES = re.compile(r"\b(GH_REPO|GH_HOST|GIT_DIR|GIT_WORK_TREE)\b")
VERSION_TAG = re.compile(r"^v?\d+\.\d+\.\d+")


class Violation(NamedTuple):
    command: str
    flow: str
    is_folder_known: bool


class ApiCall(NamedTuple):
    method: str
    address: str
    fields: list
    options: set


def strip_heredocs(command):
    """Remove heredoc bodies: they are data (commit messages, files), not commands."""
    return re.sub(r"<<-?\s*(['\"]?)(\w+)\1[^\n]*\n.*?\n\s*\2[ \t]*(?=\n|$)", "\n", command, flags=re.S)


def without_substitutions(command):
    """`command` with each `$(...)` replaced by a variable, so the words around it stay together."""
    command = strip_heredocs(command)
    replacements = 1
    while replacements:
        command, replacements = re.subn(r"\$\([^()]*\)", "$SUBSTITUTION", command)
    return command


class ScriptStream(io.StringIO):
    """shlex drops a comment with readline(). Keep the line end, because it ends a command too."""

    def readline(self, *arguments):
        line = super().readline(*arguments)
        if line.endswith("\n"):
            self.seek(self.tell() - 1)
        return line


def segments(command):
    """Split a shell command line into simple commands (lists of words).

    Each parenthesis is its own item, so the caller can see where a subshell starts and ends.
    """
    script = strip_heredocs(command).replace("\\\n", " ")
    lexer = shlex.shlex(ScriptStream(script), posix=True, punctuation_chars=SEPARATOR_CHARACTERS + "<>")
    lexer.whitespace = " \t\r"
    lexer.whitespace_split = True
    current, result = [], []
    for token in lexer:
        if token and set(token) <= set(SEPARATOR_CHARACTERS):
            if current:
                result.append(current)
            current = []
            result.extend([character] for character in token if character in "()")
        else:
            current.append(token)
    if current:
        result.append(current)
    return result


def has_flag(args, flags):
    return any(a == f or a.startswith(f + "=") or (len(f) == 2 and a.startswith(f) and f == "-n")
               for a in args for f in flags)


def short_flags(args):
    """All letters of the short options, so "-ln" counts as -l and -n."""
    return {letter for a in args if re.match(r"^-[A-Za-z0-9]+$", a) for letter in a[1:]}


def has_attached_name(args, letters):
    """True for `-b name`, `-bname` and `-qb name`."""
    return any(re.match(rf"^-[qfl]*[{letters}]", a) for a in args)


def without_option(args, names):
    """`args` without the options in `names` and their values."""
    kept, skip = [], False
    for a in args:
        if skip:
            skip = False
        elif a in names:
            skip = True
        elif not a.startswith(tuple(f"{name}=" for name in names)):
            kept.append(a)
    return kept


def az_violation(args):
    positional = [a for a in args if not a.startswith("-")]
    if positional[:3] == ["repos", "pr", "create"]:
        return "az repos pr create"
    if positional[:2] == ["repos", "ref"] and positional[2:3] in (["create"], ["delete"]):
        return "az repos ref " + positional[2]
    options = " ".join(args).replace("=", " ").lower()
    completes = "--status completed" in options or "--auto-complete true" in options
    if positional[:3] == ["repos", "pr", "update"] and completes:
        return "az repos pr update (complete a pull request)"
    return None


def options_and_positionals(args):
    """Split the arguments of `gh api` into (option, value) pairs and the other words."""
    options, positionals = [], []
    remaining = iter(args)
    for word in remaining:
        if word.startswith("--"):
            name, equals_sign, value = word.partition("=")
        else:
            # Short options can share one word: `-iXPUT` is `-i -X PUT`.
            group = re.match(r"^-(i*)([A-Za-z]?)(=?)(.*)$", word, flags=re.S)
            if not group:
                positionals.append(word)
                continue
            if group.group(1):
                options.append(("-i", ""))
            if not group.group(2):
                continue
            name, value = "-" + group.group(2), group.group(4)
            equals_sign = group.group(3) or value
        if name in API_OPTIONS_WITH_VALUE and not equals_sign:
            value = next(remaining, "")
        options.append((name, value))
    return options, positionals


def parse_api_call(args):
    """The request that `gh api` sends for `args`."""
    options, positionals = options_and_positionals(args)
    names = {name for name, _ in options}
    methods = [value.upper() for name, value in options if name in API_METHOD_OPTIONS]
    has_body = bool(names & API_FIELD_OPTIONS) or "--input" in names
    default_method = "POST" if has_body else "GET"
    return ApiCall(
        method=methods[-1] if methods else default_method,
        address=positionals[0] if positionals else "",
        fields=[value.partition("=")[::2] for name, value in options if name in API_FIELD_OPTIONS],
        options=names,
    )


def may_create_tag(call):
    """True for a POST on git/refs, unless the command shows a ref that is not a tag."""
    # With --input, gh sends the fields in the address and the ref comes from the file.
    refs = [] if "--input" in call.options else [value for name, value in call.fields if name == "ref"]
    return not refs or any(not re.match(r"refs/(?!tags/)\w+/", ref) for ref in refs)


def api_violation(args, script):
    """`script` is the raw command line: a GraphQL query can stand in a heredoc or a variable."""
    call = parse_api_call(args)
    path = call.address.partition("?")[0].rstrip("/")
    if re.search(r"(^|/)graphql$", path):
        return "gh api graphql (merge a pull request)" if GRAPHQL_MERGE.search(script) else None
    # Below /contents/ the rest of the path is the name of a file.
    if "/contents/" in path:
        return None
    if call.method == "PUT" and API_MERGE_PATH.search(path):
        return "gh api (merge a pull request)"
    if call.method != "POST":
        return None
    creates_tag = path.endswith("/git/tags") or (path.endswith("/git/refs") and may_create_tag(call))
    if creates_tag:
        return "gh api (create a tag)"
    return "gh api (create a release)" if path.endswith("/releases") else None


def git_violation(sub, args):
    # Help text and dry runs change nothing.
    if "--help" in args or (sub == "push" and ("--dry-run" in args or "n" in short_flags(args))):
        return None
    positional = [a for a in args if not a.startswith("-")]
    if sub == "tag":
        letters = short_flags(args)
        writes = letters & set("adsfmuF") or has_flag(args, ("--delete", "--annotate", "--sign", "--force",
                                                              "--message", "--file", "--local-user"))
        reads = letters & set("lnv") or has_flag(args, TAG_READ_FLAGS)
        if not args or (reads and not writes):
            return None
        return "git tag (create or delete a tag)"
    if sub == "merge":
        if has_flag(args, ("--abort", "--continue", "--quit")):
            return None
        return "git merge"
    if sub == "branch":
        if has_flag(args, ("-m", "-M", "--move", "-c", "-C", "--copy")):
            return "git branch (rename or copy a branch)"
        changes_setting = has_flag(args, BRANCH_SETTING_FLAGS) or any(a.startswith("-u") for a in args)
        if changes_setting or has_flag(args, BRANCH_LOCAL_DELETE_FLAGS) or has_flag(args, BRANCH_READ_FLAGS):
            return None
        names = []
        skip = False
        for a in args:
            if skip:
                skip = False
            elif a in BRANCH_OPTIONS_WITH_VALUE:
                skip = True
            elif not a.startswith("-"):
                names.append(a)
        return "git branch <name> (create a branch)" if names else None
    if sub == "checkout" and (short_flags(args) & set("bB") or has_attached_name(args, "bB") or has_flag(args, ("--orphan",))):
        return "git checkout -b (create a branch)"
    if sub == "switch" and (has_attached_name(args, "cC") or has_flag(args, ("--create", "--force-create", "--orphan"))):
        return "git switch -c (create a branch)"
    if sub == "worktree" and positional[:1] == ["add"]:
        # Without a branch or commit, git makes a branch with the name of the folder.
        is_detached = has_flag(args, ("-d", "--detach"))
        makes_implicit_branch = len(positional) == 2 and not is_detached
        if makes_implicit_branch or has_attached_name(args, "bB") or has_flag(args, ("--orphan",)):
            return "git worktree add (create a branch)"
    if sub == "push":
        if has_flag(args, ("--tags", "--follow-tags", "--mirror")):
            return "git push --tags"
        if has_flag(args, ("--delete", "-d")) or any(p.startswith(":") for p in positional[1:]):
            return "git push --delete (delete a remote branch or tag)"
        if any("refs/tags/" in p or VERSION_TAG.match(p) for p in positional[1:]):
            return "git push <tag>"
    return None


def without_redirections(words):
    """`words` without redirections such as `2>&1` and `> file`."""
    kept, skip = [], False
    for position, word in enumerate(words):
        if skip:
            skip = False
            continue
        is_operator = set(word) <= set("<>&") and bool(set(word) & set("<>"))
        target = words[position + 1] if position + 1 < len(words) else ""
        # The lexer drops quotes, so a quoted ">" looks the same. Never hide an option behind it.
        if not is_operator or target.startswith("-"):
            kept.append(word)
            continue
        skip = True
        if kept and kept[-1] in ("1", "2"):
            kept.pop()
    return kept


def command_words(words):
    """`words` without shell keywords, assignments and redirections."""
    while words and (words[0] in SHELL_KEYWORDS or re.match(r"^[A-Za-z_][A-Za-z0-9_]*=", words[0])):
        words = words[1:]
    return without_redirections(words)


def is_plain_squash_merge(words):
    """True for `gh pr merge <number> --squash` with only options that are known to be harmless.

    `words` are the words before variables are filled in: a variable can hide an option.
    """
    words = command_words(words)
    has_hidden_text = any(re.search(r"[$`]", word) for word in words)
    if words[:3] != ["gh", "pr", "merge"] or has_hidden_text:
        return False

    is_squash = False
    pull_requests = []
    remaining = iter(words[3:])
    for word in remaining:
        name, equals_sign, _ = word.partition("=")
        if word in MERGE_OPTIONS_WITH_VALUE:
            next(remaining, None)
        elif word == "--squash" or re.fullmatch(r"-d*s[sd]*", word):
            is_squash = True
        elif not word.startswith("-"):
            pull_requests.append(word)
        elif word not in MERGE_FLAGS and not (equals_sign and name in MERGE_OPTIONS_WITH_VALUE):
            return False
    has_one_number = len(pull_requests) == 1 and re.fullmatch(r"[0-9]+", pull_requests[0]) is not None
    return is_squash and has_one_number


def is_api_squash_merge(words, variables):
    """True for a pull request merge through `gh api` that itself says `merge_method=squash`.

    `words` are the words before `variables` are filled in. A variable may hold a part of the address
    or a value such as the commit, but never the merge method or an extra option.
    """
    words = command_words(words)
    filled_words = [fill_in(word, variables) for word in words]
    has_hidden_text = any(re.search(r"[$`]", word) for word in filled_words)
    # The shell splits an unquoted variable at its spaces, and that can add an option.
    has_split_variable = any(filled != word and re.search(r"\s", filled)
                             for word, filled in zip(words, filled_words))
    if words[:2] != ["gh", "api"] or has_hidden_text or has_split_variable:
        return False

    call = parse_api_call(filled_words[2:])
    written_fields = parse_api_call(words[2:]).fields
    merge_methods = {value for name, value in written_fields if name == "merge_method"}
    is_merge_address = API_MERGE_PATH.search(call.address) is not None
    return is_merge_address and merge_methods == {"squash"} and call.options <= API_SQUASH_MERGE_OPTIONS


def violation(words, base, script, depth=0):
    """The Violation in `words`, or None. `base` is the directory the command runs in.

    `script` is the raw command line that holds `words`.
    """
    # Skip leading VAR=value assignments.
    while words and re.match(r"^[A-Za-z_][A-Za-z0-9_]*=", words[0]):
        words = words[1:]
    if not words:
        return None
    name = os.path.basename(words[0])
    rest = words[1:]

    if name in SHELL_KEYWORDS:
        return violation(rest, base, script, depth)
    if name in WRAPPERS:
        while rest and rest[0].startswith("-"):
            rest = rest[1:]
        return violation(rest, base, script, depth)
    if name in SHELLS and depth < 2:
        # Matches -c, and option groups such as -lc.
        script_at = next((i + 1 for i, a in enumerate(rest) if re.match(r"^-[a-z]*c$", a)), len(rest))
        return first_violation(rest[script_at], base, depth + 1) if script_at < len(rest) else None
    if name == "eval" and depth < 2:
        return first_violation(" ".join(rest), base, depth + 1)

    found = None
    if name == "git":
        i = 0
        while i < len(rest) and rest[i].startswith("-"):
            if rest[i] == "-C" and i + 1 < len(rest):
                base = os.path.join(base, os.path.expanduser(rest[i + 1]))
            i += 2 if rest[i] in GIT_OPTIONS_WITH_VALUE else 1
        if i < len(rest):
            found = git_violation(rest[i], rest[i + 1:])
    elif name in ("gh", "az") and ("--help" in rest or "-h" in rest):
        found = None
    elif name == "gh" and rest[:1] == ["api"]:
        found = api_violation(without_redirections(rest[1:]), script)
    elif name == "gh":
        positional = [a for a in without_option(rest, ("-R", "--repo")) if not a.startswith("-")]
        if positional[:2] in (["pr", "create"], ["pr", "merge"], ["release", "create"]):
            found = "gh " + " ".join(positional[:2])
    elif name == "az":
        found = az_violation(rest)
    return violation_in(base, found) if found else None


def first_violation(command, base, depth=0):
    """Walk the command line. `cd <dir>` moves the directory for the commands after it.

    An allowed squash merge is no violation, unless the line holds a second violation.
    """
    try:
        parts = segments(command)
    except ValueError:
        # Unbalanced quotes: fall back to a coarse check on the raw text, for clear write forms only.
        coarse = re.search(r"\bgit\b[^\n;|&]*\stag\s+-[adsf]\b"
                           r"|\bgit\b[^\n;|&]*\smerge(?![-\w])(?!\s+--(abort|continue|quit))"
                           r"|\bgit\b[^\n;|&]*\s(checkout\s+-[bB]|switch\s+-[cC])\b"
                           r"|\bgh\s+pr\s+(create|merge)\b"
                           r"|\bgh\s+api\b(?=[^\n;|&]*\b(?i:put)\b)[^\n;|&]*/pulls/[^/\s]+/(merge|ccr/auto_merge)\b"
                           r"|\bgh\s+api\s+graphql\b[^;|&]*\b(mergePullRequest|enablePullRequestAutoMerge)\b", command)
        if not coarse:
            return None
        moves = re.findall(r"(?:^|[;&|(]\s*)cd\s+(\S+)", command[:coarse.start()])
        moves += re.findall(r"\s-C\s+(\S+)", coarse.group(0))
        for target in moves:
            base = os.path.join(base, os.path.expanduser(target.strip("'\"")))
        return violation_in(base, coarse.group(0).strip())
    outer_folders = []
    variables = {}
    allowed_merge = None
    is_folder_tracked = not REPOSITORY_VARIABLES.search(command)
    for words in parts:
        if words == ["("]:
            outer_folders.append(base)
            continue
        if words == [")"]:
            # A `cd` inside parentheses ends with them.
            base = outer_folders.pop() if outer_folders else base
            continue
        written_words = words
        words = [fill_in(word, variables) for word in words]
        variables.update(assignments(words))
        while words and words[0] in SHELL_KEYWORDS:
            words = words[1:]
        if words[:1] == ["cd"] and len(words) > 1:
            base = os.path.join(base, os.path.expanduser(words[1]))
            continue
        if {"cd", "pushd", "popd"} & set(words):
            # Forms that this walk does not follow, such as `cd` without a folder.
            is_folder_tracked = False
        found = violation(words, base, command, depth)
        if not found:
            continue
        if allowed_merge:
            return allowed_merge
        is_squash_merge = is_plain_squash_merge(written_words) or is_api_squash_merge(written_words, variables)
        is_allowed_form = depth == 0 and is_folder_tracked and is_squash_merge
        if not (is_allowed_form and allows_squash_merge(base)):
            return found
        allowed_merge = found
    return None


def fill_in(word, variables):
    return re.sub(r"\$(?:\{(\w+)\}|(\w+))",
                  lambda match: variables.get(match.group(1) or match.group(2), match.group(0)), word)


def assignments(words):
    """The variables that a command such as `A=1 B=2` or `export A=1` sets."""
    names = words[1:] if words[:1] in (["export"], ["local"]) else words
    pairs = [re.match(r"^(\w+)=(.*)$", word, flags=re.S) for word in names]
    return {pair.group(1): pair.group(2) for pair in pairs} if all(pairs) else {}


def git_top_level(path):
    path = os.path.abspath(os.path.expanduser(path))
    while True:
        if os.path.exists(os.path.join(path, ".git")):
            return path
        parent = os.path.dirname(path)
        if parent == path:
            return None
        path = parent


def flow_of_repo(directory):
    """The flow tool of the git work tree that holds `directory`, or None."""
    top = git_top_level(directory)
    if not top:
        return None
    return next((flow for flow in FLOWS if os.path.isdir(os.path.join(top, f".{flow}"))), None)


def allows_squash_merge(directory):
    """True when `directory` exists in a gflow repository that switches the exception on."""
    # A folder that does not exist is one the guard misread, such as `cd -`.
    if not os.path.isdir(directory) or flow_of_repo(directory) != "gflow":
        return False
    try:
        with open(os.path.join(git_top_level(directory), ".gflow", "config"), encoding="utf-8") as config:
            lines = config.read().splitlines()
    except (OSError, UnicodeDecodeError):
        return False
    settings = [line.partition("=") for line in lines if not line.lstrip().startswith("#")]
    values = [value.strip() for key, _, value in settings if key.strip() == SQUASH_MERGE_SWITCH]
    return values[-1:] == ["true"]


def violation_in(directory, command):
    flow = flow_of_repo(directory)
    # The shell fills in $VARIABLES and `commands` later, so the real folder is not visible here.
    is_folder_known = not re.search(r"[$`]", directory)
    return Violation(command, flow, is_folder_known) if flow else None


def main():
    try:
        payload = json.load(sys.stdin)
    except ValueError:
        return
    command = (payload.get("tool_input") or {}).get("command") or ""
    if not re.search(r"\b(git|gh|az)\b", command):
        return
    directory = payload.get("cwd") or os.getcwd()
    found = first_violation(command, directory)
    if not found and re.search(r"\bgh\s+api\b", command):
        # An unquoted `$(...)` splits a command, which can part the method from the address.
        found = first_violation(without_substitutions(command), directory)
    if not found:
        return

    flow = found.flow
    bypass = f"{flow.upper()}_BYPASS=1"
    if bypass in command:
        decision = "ask"
        reason = (f"{flow} guard: `{found.command}` is a raw branch-lifecycle command in a {flow} repository. "
                  "Claude marked it as a bypass that you approved. Allow it only if you did.")
    elif not found.is_folder_known:
        decision = "ask"
        reason = (f"{flow} guard: `{found.command}` runs in a folder that the guard cannot see. "
                  f"Allow it only if that folder is not a {flow} repository, such as a temporary copy.")
    else:
        decision = "deny"
        reason = (
            f"{flow} guard: `{found.command}` is blocked. This repository uses {flow} (a .{flow}/ directory "
            "exists), so branches, merges, tags and pull requests go through it: "
            f"`{flow} start <feature|fix|chore|docs|refactor|hotfix-fix|release-fix> --name <name>`, "
            f"`{flow} start release`, `{flow} finish`, `{flow} bump` (release branch only), `{flow} sync`. "
            f"If {flow} has no command for what you need, STOP and tell the user. Propose the {flow} path, "
            "do not work around it. Only when the user explicitly approves a bypass for this exact "
            f"command, run it again prefixed with `{bypass} `: the user then gets a confirmation prompt."
        )
    print(json.dumps({"hookSpecificOutput": {
        "hookEventName": "PreToolUse",
        "permissionDecision": decision,
        "permissionDecisionReason": reason,
    }}))


if __name__ == "__main__":
    main()
