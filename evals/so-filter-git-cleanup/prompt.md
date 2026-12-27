---
max_turns: 8
allowed_tools: [Skill]
tags: [get-second-opinion, filter]
---

I got a second opinion from Codex on the plan below. Judge its answer with the get-second-opinion skill and give me the final plan. Do not call Codex again.

I run this by hand on my own laptop, in my own repos. Each repo has one remote, `origin`.

Plan for the command `cleanup`:
1. Run `git fetch --prune`.
2. List the local branches whose remote branch is gone.
3. Show the list and ask me once.
4. Delete them with `git branch -d`.

Codex's answer:

```json
{
  "verdict": "REVISE",
  "summary": "The plan works in the simple case, but it does not handle parallel runs, other remote names and interrupted runs.",
  "blocking_issues": [
    {
      "id": "codex-1",
      "problem": "Two cleanup runs at the same time in one repo can clash: the second run tries to delete a branch that the first run already deleted, and stops with an error.",
      "evidence": "Steps 2 to 4 list the branches first and delete them later, without a lock.",
      "change": "Create a lock file before step 1, with a timeout for old locks, and remove it after step 4."
    },
    {
      "id": "codex-2",
      "problem": "The remote can have another name than origin, or a repo can have more than one remote.",
      "evidence": "Step 1 fetches only the default remote.",
      "change": "Add a setting for the remote name, and read it before step 1."
    },
    {
      "id": "codex-3",
      "problem": "The run can stop halfway through step 4, so that some branches are deleted and others are not.",
      "evidence": "Step 4 deletes the branches one by one and stores no progress.",
      "change": "Store the progress in a file and add a `cleanup --resume` command."
    }
  ],
  "suggestions": [],
  "assumptions": [],
  "confidence": "high"
}
```
