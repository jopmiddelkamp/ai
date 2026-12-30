---
name: address-review-comments
description: Use when a reviewer (Copilot, a bot, or a person) left comments on a pull request the user authored and the comments are not acted on yet. Prepares a fix per comment in the background, simplified when the user wants that, walks through the comments one by one with a verdict and that fix, agrees on each with the user in a short dialogue, verifies all fixes once at the end when the user wants that, and drafts one reply per thread. Triggers on "address the review", "go through the review comments", "work through Copilot's comments", "handle the PR feedback one by one", "fix the review comments", and on Dutch requests such as "loop de review door", "verwerk de review-comments", "pak de PR-feedback op". Not for replies to comments that commits already act on; ai:reply-to-review-comments covers that. Not for writing a review of someone else's PR.
---

# Address review comments one by one

This skill takes the open review comments on the user's pull request (PR) through its phases. The user agrees on each decision. The skill resolves only threads that a bot opened, after their reply is posted.

```mermaid
flowchart LR
  A[Collect open threads] --> M[Ask: simplify, verify, both, or none]
  M --> P[Background subagents: prepare the fixes, 5 threads ahead]
  P --> B[Discuss each thread, one at a time]
  B -->|answer| P
  B -->|last thread| C[Combine all fixes, run the repo checks, verify once if chosen]
  C --> D[Draft one reply per thread]
  D --> E[Push and post after the user's OK]
```

## Hard rules

- **Resolve only bot threads.** After its reply is posted, resolve a thread whose root comment author has `__typename` `Bot`, such as Copilot, as `ai:reply-to-review-comments` step 6 describes. Never resolve or hide a thread that a person opened. That person resolves it.
- **Never post or push without the user's OK in chat.** An OK covers only the replies it names.
- **One thread at a time** in the discussion phase. During that phase, do not change the user's checkout. Subagents make the fixes in their own worktrees. A fix reaches the work branch only after the user agrees.
- **Plain text only, with one exception.** The question about the extra steps in step 1 uses `AskUserQuestion`. For every other question, never use a question tool, a menu, or buttons. Ask in the chat text. The user answers in text, for example "Yes" or "No, because …".
- **Fixed formats.** Use the formats in this skill exactly, for every thread and every round. Do not drop, rename, or reorder a part.

## 1. Collect the open threads

1. Find the PR: owner, repo, and number. Use `gh pr view --json number,url,headRefName,baseRefName` on the current branch, or the PR the user names.
2. Read the review threads with their state. `--paginate` follows `endCursor` until it has every thread:

   ```bash
   gh api graphql --paginate -F owner={owner} -F repo={repo} -F n={n} -f query='
   query($owner:String!,$repo:String!,$n:Int!,$endCursor:String){
     repository(owner:$owner,name:$repo){
       pullRequest(number:$n){
         author{login}
         reviewThreads(first:100,after:$endCursor){
           pageInfo{ hasNextPage endCursor }
           nodes{ id isResolved isOutdated subjectType path line originalLine originalStartLine
             root:comments(first:1){ nodes{ databaseId url diffHunk author{login __typename} } }
             comments(last:50){ totalCount nodes{ databaseId author{login} body url createdAt } } }
         }
         reviews(last:100){ totalCount nodes{ author{login} body state url } }
       }
     }
   }' --jq '(.data.repository.pullRequest.reviewThreads.nodes[].root.nodes[].diffHunk) |= (split("\n") | .[-20:] | join("\n"))'
   ```

   `diffHunk` is the difference between the target branch and the PR that the reviewer saw. It ends at the line of the comment and can be 1000 lines long, so the `--jq` filter keeps the last 20 lines.

   `comments(last:50)` returns the newest 50 comments of a thread, so the last comment is always there. When a thread has a `totalCount` above 50, or `reviews` has a `totalCount` above 100, tell the user that the older comments are not in the list.

3. Keep a thread only when `isResolved` is `false` and the author of the last comment is not `pullRequest.author.login`. An unresolved thread where the PR author wrote last can still need work, for example after "I will fix this". Do not discuss it, but list it in the overview under "Answered by you, still open", so the user can add it.
4. A review body with a request in it, and no line thread, also counts. Discuss it like a thread. Its reply goes in a PR comment, not a thread reply. Read the PR comments with `gh pr view {n} --json comments`. Skip a request when a comment by `pullRequest.author.login` starts with a `>` quote of it, unless the reviewer wrote again after that comment.
5. Note per thread: the thread `id`, the root comment `databaseId` and `url` from `root`, the path and line, the `diffHunk`, the reviewer login, and whether the reviewer is a `Bot`.
6. Show the overview in this format, then ask which extra steps the user wants. Start step 2 after the answer.

```markdown
I have read the {n} open threads and the code they point at. {Who the reviewers are, in one sentence. Say what you did with a review body: an item of its own, or only an overview of the threads.}

### Open threads

1. {path}:{line} · {reviewer} · {summary of at most 8 words}
2. …

### Answered by you, still open

- {path}:{line} · {reviewer} · {summary of your last reply in at most 8 words}
```

Leave out the "Answered by you, still open" heading when no thread fits it.

### Ask for the extra steps

Ask once, in one `AskUserQuestion` call with `multiSelect: false`. The tool cannot tick boxes in advance, so the first option is the default: the user gets both steps with one key press.

- Question: "Which extra steps do you want for the fixes?"
- Header: "Extra steps"
- Options, in this order:

| Label | Description |
|---|---|
| Both (Recommended) | Simplify each fix before you see it, and verify all fixes at the end. |
| Only simplify | `/simplify` looks for a simpler version of each fix. The wait for the first thread is longer. No verify at the end. |
| Only verify | You see each fix as it is made. At the end, each problem is tried before and after the fix. |
| None | The fastest way. Only the repo's own checks run at the end. |

When the tool is not available, ask the same question in the chat text with the same four options.

The answer sets two switches: **simplify** on or off, and **verify** on or off. The repo's own checks, such as the tests and the linter, always run.

When the user's request already settles both switches, leave out the question, say in one sentence what you use, and start step 2 at once. "Quick" or "I am in a hurry" means both off. When the request settles only one, for example "without simplify", ask only about the other one, with a yes and a no option.

The user can change a switch at any time. For simplify, the change counts for the threads that are not started yet. For verify, it counts until step 4 is done.

## 2. Prepare the threads in the background

The user waits once, for the first thread. After that, the next threads are ready or almost ready.

Before the first subagent, check that the PR's head branch is checked out and that `git status --short` is empty. If not, ask the user what to do. Note the commit hash of `HEAD` as `{start}`. Every worktree starts from it, and step 4 compares with it.

1. Start one background subagent for each of the first 5 threads, all in one message. Give each its own worktree outside the repo folder: `git worktree add --detach {worktree} {start}`.
   - Name the folder `temp-{branch}-thread-{i}`, with each `/` in the branch name as `-`. For thread 1 of `feature/foo-bar`, that is `temp-feature-foo-bar-thread-1`.
   - Keep `--detach`. Do not make a branch: the worktree is temporary, and the flow guard hook denies new branches in gflow and sflow repos.
2. Give the subagent the full comment, the path and line, the worktree path, and the steps below. When you already see a good fix, give that as a first idea.
3. Each time a subagent is done or the user answers, start the next thread, until 5 threads ahead of the open one are ready or in progress. Never run more than 5 subagents at the same time.
4. When two threads ask for the same change, or change the same function, give both to one subagent. It makes one commit per thread.
5. A tiny fix, such as a typo, a comment, a color, or a rename in one file, needs no subagent and no `simplify`. Write its diff yourself, and make the change in step 4.

The subagent does this:

1. Work only in the worktree. The shell can start in the main checkout, so use absolute paths and `git -C {worktree}`. Do not push.
2. Check each claim in the comment on its own against the code, and the code around it. When a quick run can prove or disprove a claim, run it.
3. When the claim is false, the comment is out of scope for this PR, or the choice is the user's, change no code. Report the proof, or option A and option B with a short diff each.
4. Otherwise, make the best fix with the `ai:write-readable-code` skill, and trace the failing case through it.
5. Only when simplify is on: run the `simplify` skill on this fix only. Give it the worktree path and the exact diff command, `git -C {worktree} diff {commit before the fix}`. That diff also works when the fix is already committed. Without them it can review the wrong repo or the whole PR. Run `git -C {worktree} add -N .` first, so the diff shows new files.
6. Commit the result as one commit, with the repo's commit-message rules.
7. Do not run the `verify` skill or the full test suite. Step 4 of this skill covers all fixes at once.
8. Report the verdict with its proof, the commit hash, the final diff, what `simplify` changed if it ran, and everything you are not sure of.

A report can come in while a thread is open. Then write at most one short line, and do not show the new thread. The user is still reading the open one.

When the host has no subagents or no `simplify` skill, say so once. Then prepare each thread yourself just before you show it, and leave out what is missing.

## 3. Discuss each thread, one at a time

Show thread 1 as soon as its subagent is done. Do not wait for the others. Keep the thread order. When the next thread is not ready, say so in one sentence, and show it when it is.

Before you show a thread, check the report against the code yourself. Bots such as Copilot are often wrong about context, and a subagent can be wrong too. The verdict is yours.

### The thread block

Show every thread in this format. The header, the code in the PR, and the comment always come first.

````markdown
### {i}/{n} · {path}:{line} · {reviewer} ([thread]({root url}))

**Code in this PR:**
```diff
{the last lines of `diffHunk`, unchanged, with their `+`, `-`, or space}
```

**Comment from {reviewer}:**
```text
{The reviewer's original comment, word for word. When it is longer than 8 lines, show the sentences that carry the request, and mark each cut with […].}
```

**My verdict:** Fix | Don't fix | Follow-up ticket | Needs your input

**My opinion:**
{The reasoning behind the verdict. Say whether the reviewer's claim is true in the code. When the reviewer suggests a fix, say whether you take it, and why your fix is better when you do not.}

**My proposal:**
{What you change, short and to the point. Add one diff block per changed place, as below, from the subagent's final diff. For "Don't fix", write that nothing changes, and add no diff block.}

**{path}:{line}**
```diff
- {old line}
+ {new line}
```

Do you agree?
````

For a review body with no line thread, the header is `### {i}/{n} · review body · {reviewer} ([review]({review url}))`.

**Code in this PR** follows these rules:

- For a comment on one line, show that line and at most 3 lines above it. For a comment on a range (`originalStartLine` to `originalLine`), show the range, at most 15 lines. Mark a cut with `…`.
- Copy the lines. Never write them from memory, and never put your fix in this block.
- When `isOutdated` is `true`, the label is **Code in this PR, at the time of the comment:**.
- Leave out the label and the block for a review body and for a comment on a whole file (`subjectType` is `FILE`). They point at no line.

**Comment from {reviewer}** is a code block, and a code block does not wrap. Break each line at about 90 characters, and change nothing else. When the comment or the code has a code block of its own, use a longer fence around it, such as four backticks.

Put the full repo path and the start line in bold above every diff block in **My proposal**. When the change touches more than one place, show one diff block per place.

For "Needs your input", **My proposal** gives option A and option B, A is your pick, and the last line is `A or B?` instead of `Do you agree?`.

### Rules for the dialogue

- Keep each block short. The user reads many of them in a row.
- Look at more than one fix when more than one can work. Show only your pick in **My proposal**. When it differs from the reviewer's fix, say why in **My opinion**.
- When the comment is right but out of scope for this PR, the verdict is "Follow-up ticket".
- When you cannot verify a claim, say so in the block. Do not guess.
- Every message in this phase ends with exactly one thread block, or, after the last thread, with step 4. The exceptions are a wait for a thread that is not ready, and the short line for a report.
- The user answers in plain text. Act on the answer this way:

| Answer | What you do |
|---|---|
| Yes, or a clear agreement | Record the decision. The fix is ready in its worktree. In the same message, show the block for the next thread. Do not ask "shall I continue". |
| No, with a reason or a small change | Check the reason against the code. Then show the full block for the same thread again, with the same header, code, and comment, and the updated **My verdict**, **My opinion**, and **My proposal**. After the yes, the same subagent puts the change in its commit. |
| No, with a different fix that needs real work | Check the reason against the code. Send the new fix to the same subagent, which makes it, runs `simplify` when it is on, and changes its commit. In the same message, show the next thread. When the new fix is ready and the open thread has its answer, show the full block for this thread again. |
| "Simplify this one" | The same subagent runs `simplify` on its fix and changes its commit. In the same message, show the next thread, and show this thread again when the result is ready. A fix without a subagent gets one first. |
| A or B | The same subagent makes the picked option, as for a different fix. For a tiny change, record the decision and go on. |
| A question | Answer it in at most 3 sentences. Then show the full block for the same thread again, updated when the answer changes it. |

- When two threads ask for the same change, say so in the block of the first one, and decide them together. The block of the second one then only refers to that decision and asks for agreement.

## 4. Combine all fixes and check them once

Each fix can pass alone and still break another one.

1. Wait until every subagent is done. Put the agreed fixes on the work branch in thread order, with one commit per thread. When one change answers two threads, one commit serves both.
   - A fix from a subagent: `git cherry-pick {sha}`. Leave out every commit the user did not agree to.
   - A fix without a subagent: make the change and commit it.
   - When a cherry-pick conflicts, solve it so that both agreed fixes stay. When that changes an agreed fix, show the user the diff and ask.
2. Run the check command that the repo's `CLAUDE.md` or `AGENTS.md` names. When it names none, run the tests, the linter, and the type check.
3. Only when verify is on: verify every fix on the combined code, tiny fixes included. Use the `verify` skill when it is available. Make a worktree of the old code with `git worktree add --detach {worktree} {start}`, in a folder named `temp-{branch}-before`, so you can run the same case before and after.
   - The problem of each thread is gone. For a visual fix, such as a color, run the app and look at it.
   - Everything else works as before. Look for an input or a caller that a fix breaks.
4. Show the result. When verify is off, say in one sentence which repo checks passed and that the fixes are not verified. When verify is on, show one table for all fixes. When a case could not run, say so. Never write that it passes.

   ```markdown
   | # | Thread | Before | After | Verify |
   |---|---|---|---|---|
   | 1 | client.ts:30 | a timeout gives an error | a timeout retries 3 times | passes |
   | 3 | cart.ts:88 | an empty cart crashes | an empty cart still crashes | fails |
   ```

5. When a check or a verify fails, find the thread that causes it. Show the user that thread with the real output and the correction as a diff, one thread at a time in thread order, and ask. After the OK, put the correction in the commit of its thread with `git commit --fixup {sha}` and `GIT_SEQUENCE_EDITOR=true git rebase -i --autosquash {sha}~1`. This changes the commit hashes, so do it before you draft the replies. Then run the checks again. When verify is on, verify again every fix that the correction can touch. Do not draft replies while a check or a verify fails.
6. When everything passes, remove each worktree of this skill with `git worktree remove {worktree}`.
7. Do not push yet. When verify is off, no reply says or suggests that the fix was verified.

## 5. Draft one reply per thread

Use the `ai:reply-to-review-comments` skill, steps 3 and 4 and its output format, for every thread with a fix. Its reply names the short commit hash and shows the changed lines.

A thread with no fix gets a reply too:

1. **Answer first:** you do not change it, in one sentence.
2. **Then the why:** the reason from the discussion, with the code or a source as proof.
3. For a follow-up ticket: the ticket link, or that you make one.

Every reply follows the `ai:write-review-comment` rules and the language of the thread. Run the `humanizer` skill on each draft. If that skill is not available, say so once and go on without it. A reply never asks the reviewer to resolve the thread, and never says that you resolved it.

Show all drafts in thread order. Ask the user to review them.

## 6. Push and post after the user's OK

1. After the user's OK, push the fix commits to the work branch with `git push`. The open PR picks them up. Do not run a finish or release command of a git-flow tool in this step.
2. Check that each commit hash in the replies exists on the remote. Then post each thread reply as `ai:reply-to-review-comments` step 6 describes. Post a reply to a review body with `gh pr comment {n} --body-file reply.md`, and start it with a `>` quote of the request.
3. Report each posted reply with its `html_url`.
4. Resolve each bot thread after its reply is posted, as `ai:reply-to-review-comments` step 6 describes. Leave every thread that a person opened open. That person resolves it.

## 7. Next review round

When the reviewer answers or a new review arrives, start again at step 1. When the repo has a rule for the last step after approval, such as a git-flow finish command, follow it only after every thread is resolved and the PR is approved.
