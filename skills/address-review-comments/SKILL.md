---
name: address-review-comments
description: Use when a reviewer (Copilot, a bot, or a person) left comments on a pull request the user authored and the comments are not acted on yet. Walks through the comments one by one, gives a verdict and a preferred fix for each, agrees on it with the user in a short dialogue, then makes all agreed fixes and drafts one reply per thread. Triggers on "address the review", "go through the review comments", "work through Copilot's comments", "handle the PR feedback one by one", "fix the review comments", and on Dutch requests such as "loop de review door", "verwerk de review-comments", "pak de PR-feedback op". Not for replies to comments that commits already act on; ai:reply-to-review-comments covers that. Not for writing a review of someone else's PR.
---

# Address review comments one by one

This skill takes the open review comments on the user's pull request (PR) through its phases. The user agrees on each decision. The skill resolves only threads that a bot opened, after their reply is posted.

```mermaid
flowchart LR
  A[Collect open threads] --> B[Discuss each thread, one at a time]
  B --> C[Make all agreed fixes]
  C --> D[Draft one reply per thread]
  D --> E[Push and post after the user's OK]
```

## Hard rules

- **Resolve only bot threads.** After its reply is posted, resolve a thread whose root comment author has `__typename` `Bot`, such as Copilot, as `ai:reply-to-review-comments` step 6 describes. Never resolve or hide a thread that a person opened. That person resolves it.
- **Never post or push without the user's OK in chat.** An OK covers only the replies it names.
- **One thread at a time** in the discussion phase. Do not change code during that phase.
- **Plain text only.** Never use a question tool, a menu, or buttons, such as `AskUserQuestion`, in any phase. Ask in the chat text. The user answers in text, for example "Yes" or "No, because …".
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
           nodes{ id isResolved isOutdated path line
             root:comments(first:1){ nodes{ databaseId url author{login __typename} } }
             comments(last:50){ totalCount nodes{ databaseId author{login} body url createdAt } } }
         }
         reviews(last:100){ totalCount nodes{ author{login} body state url } }
       }
     }
   }'
   ```

   `comments(last:50)` returns the newest 50 comments of a thread, so the last comment is always there. When a thread has a `totalCount` above 50, or `reviews` has a `totalCount` above 100, tell the user that the older comments are not in the list.

3. Keep a thread only when `isResolved` is `false` and the author of the last comment is not `pullRequest.author.login`. An unresolved thread where the PR author wrote last can still need work, for example after "I will fix this". Do not discuss it, but list it in the overview under "Answered by you, still open", so the user can add it.
4. A review body with a request in it, and no line thread, also counts. Discuss it like a thread. Its reply goes in a PR comment, not a thread reply. Read the PR comments with `gh pr view {n} --json comments`. Skip a request when a comment by `pullRequest.author.login` starts with a `>` quote of it, unless the reviewer wrote again after that comment.
5. Note per thread: the thread `id`, the root comment `databaseId` and `url` from `root`, the path and line, the reviewer login, and whether the reviewer is a `Bot`.
6. Show the overview in this format. Then, in the same message, show the block for thread 1 (step 2).

```markdown
I have read the {n} open threads and the code they point at. {Who the reviewers are, in one sentence. Say what you did with a review body: an item of its own, or only an overview of the threads.}

### Open threads

1. {path}:{line} · {reviewer} · {summary of at most 8 words}
2. …

### Answered by you, still open

- {path}:{line} · {reviewer} · {summary of your last reply in at most 8 words}
```

Leave out the "Answered by you, still open" heading when no thread fits it.

## 2. Discuss each thread, one at a time

Before you give a verdict, read the code the comment is about, and the code around it. Check the reviewer's claim against the code. Bots such as Copilot are often wrong about context, so a claim is not true because a reviewer made it.

### The thread block

Show every thread in this format. The header and the quote always come first.

````markdown
### {i}/{n} · {path}:{line} · {reviewer} ([thread]({root url}))

> {The reviewer's original comment, word for word. When it is longer than 8 lines, quote the sentences that carry the request, and mark each cut with […].}

**My verdict:** Fix | Don't fix | Follow-up ticket | Needs your input

**My opinion:**
{The reasoning behind the verdict. Say whether the reviewer's claim is true in the code. When the reviewer suggests a fix, say whether you take it, and why your fix is better when you do not.}

**My proposal:**
{What you change, short and to the point. Add one diff block per changed place, as below. For "Don't fix", write that nothing changes, and add no diff block.}

**{path}:{line}**
```diff
- {old line}
+ {new line}
```

Do you agree?
````

For a review body with no line thread, the header is `### {i}/{n} · review body · {reviewer} ([review]({review url}))`.

Put the full repo path and the start line in bold above every diff block. When the change touches more than one place, show one diff block per place.

For "Needs your input", **My proposal** gives option A and option B, A is your pick, and the last line is `A or B?` instead of `Do you agree?`.

### Rules for the dialogue

- Keep each block short. The user reads many of them in a row.
- Look at more than one fix when more than one can work. Show only your pick in **My proposal**. When it differs from the reviewer's fix, say why in **My opinion**.
- When the comment is right but out of scope for this PR, the verdict is "Follow-up ticket".
- When you cannot verify a claim, say so in the block. Do not guess.
- Every message in this phase ends with exactly one thread block, or with the decision table after the last thread.
- The user answers in plain text. Act on the answer this way:

| Answer | What you do |
|---|---|
| Yes, or a clear agreement | Record the decision. In the same message, show the block for the next thread. Do not ask "shall I continue". |
| No, with a reason or a different fix | Check the reason against the code. Then show the full block for the same thread again, with the same header and quote, and the updated **My verdict**, **My opinion**, and **My proposal**. |
| A question | Answer it in at most 3 sentences. Then show the full block for the same thread again, updated when the answer changes it. |

- When two threads ask for the same change, say so in the block of the first one, and decide them together. The block of the second one then only refers to that decision and asks for agreement.

After the last thread, show a decision table:

```markdown
| # | Thread | Decision | Fix |
|---|---|---|---|
| 1 | client.ts:30 | Fix, reviewer's way | retry with backoff on timeout |
| 2 | orders.ts:12 | Don't fix | the value is never null here |
```

## 3. Make all agreed fixes

1. Make each fix exactly as agreed. When a fix turns out different from the agreement, stop and ask.
2. Use the `ai:write-readable-code` skill for the code, and follow the project's own rules.
3. Run the check command that the repo's `CLAUDE.md` or `AGENTS.md` names. When it names none, run the tests, the linter, and the type check. Report a failure with its output. Do not draft replies while a check fails.
4. Make one commit per thread, so each reply can name its own commit. When one change answers two threads, one commit serves both. Follow the repo's commit-message rules.
5. Do not push yet.

## 4. Draft one reply per thread

Use the `ai:reply-to-review-comments` skill, steps 3 and 4 and its output format, for every thread with a fix. Its reply names the short commit hash and shows the changed lines.

A thread with no fix gets a reply too:

1. **Answer first:** you do not change it, in one sentence.
2. **Then the why:** the reason from the discussion, with the code or a source as proof.
3. For a follow-up ticket: the ticket link, or that you make one.

Every reply follows the `ai:write-review-comment` rules and the language of the thread. Run the `humanizer` skill on each draft. If that skill is not available, say so once and go on without it. A reply never asks the reviewer to resolve the thread, and never says that you resolved it.

Show all drafts in thread order. Ask the user to review them.

## 5. Push and post after the user's OK

1. After the user's OK, push the fix commits to the work branch with `git push`. The open PR picks them up. Do not run a finish or release command of a git-flow tool in this step.
2. Check that each commit hash in the replies exists on the remote. Then post each thread reply as `ai:reply-to-review-comments` step 6 describes. Post a reply to a review body with `gh pr comment {n} --body-file reply.md`, and start it with a `>` quote of the request.
3. Report each posted reply with its `html_url`.
4. Resolve each bot thread after its reply is posted, as `ai:reply-to-review-comments` step 6 describes. Leave every thread that a person opened open. That person resolves it.

## 6. Next review round

When the reviewer answers or a new review arrives, start again at step 1. When the repo has a rule for the last step after approval, such as a git-flow finish command, follow it only after every thread is resolved and the PR is approved.
