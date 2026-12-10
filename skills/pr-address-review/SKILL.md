---
name: pr-address-review
description: Use when a reviewer (Copilot, a bot, or a person) left comments on a pull request the user authored and the comments are not acted on yet. Walks through the comments one by one, gives a verdict and a preferred fix for each, agrees on it with the user in a short dialogue, then makes all agreed fixes and drafts one reply per thread. Triggers on "address the review", "go through the review comments", "work through Copilot's comments", "handle the PR feedback one by one", "fix the review comments", and on Dutch requests such as "loop de review door", "verwerk de review-comments", "pak de PR-feedback op". Not for replies to comments that commits already act on; ai:pr-reply covers that. Not for writing a review of someone else's PR.
---

# Address review comments one by one

This skill takes the open review comments on the user's pull request (PR) through four phases. The user agrees on each decision. The skill never resolves a thread.

```mermaid
flowchart LR
  A[Collect open threads] --> B[Discuss each thread, one at a time]
  B --> C[Make all agreed fixes]
  C --> D[Draft one reply per thread]
  D --> E[Push and post after the user's OK]
```

## Hard rules

- **Never resolve a thread.** The person who opened a thread resolves it. Do not call the `resolveReviewThread` GraphQL mutation or any tool that resolves or hides a review comment. This holds after the replies are posted too.
- **Never post or push without the user's OK in chat.** An OK covers only the replies it names.
- **One thread at a time** in the discussion phase. Do not change code during that phase.

## 1. Collect the open threads

1. Find the PR: owner, repo, and number. Use `gh pr view --json number,url,headRefName,baseRefName` on the current branch, or the PR the user names.
2. Read the review threads with their state:

   ```bash
   gh api graphql -F owner={owner} -F repo={repo} -F n={n} -f query='
   query($owner:String!,$repo:String!,$n:Int!){
     repository(owner:$owner,name:$repo){
       pullRequest(number:$n){
         reviewThreads(first:100){
           nodes{ isResolved isOutdated path line
             comments(first:50){ nodes{ databaseId author{login} body url createdAt } } }
         }
         reviews(first:50){ nodes{ author{login} body state url } }
       }
     }
   }'
   ```

3. Keep a thread only when `isResolved` is `false` and the last comment is not an answer from the PR author.
4. A review body with a request in it, and no line thread, also counts. Discuss it like a thread. Its reply goes in a PR comment, not a thread reply.
5. Note per thread: the root comment `databaseId`, the `url`, the path and line, and the reviewer login.
6. Show a numbered list of the open threads: number, `path:line`, reviewer, and a summary of at most 8 words. Then start with thread 1.

## 2. Discuss each thread, one at a time

Before you give a verdict, read the code the comment is about, and the code around it. Check the reviewer's claim against the code. Bots such as Copilot are often wrong about context, so a claim is not true because a reviewer made it.

Then show one short block per thread:

```markdown
### 2/7 · src/api/client.ts:30 · Copilot ([thread](url))

> One-line summary of what the reviewer asks.

**Verdict:** Fix | Don't fix | Needs your input
**Reviewer's fix:** Agree | Better way | n/a
**My proposal:** what to change, in one or two sentences, or a small code snippet.
**Why:** at most 3 bullets. When you propose a better way, say why it beats the reviewer's fix.

Agree?
```

Rules for the dialogue:

- Keep each block short. The user reads many of them in a row.
- Look at more than one fix when more than one can work. Show only your pick, and the reviewer's fix when it differs.
- When the comment is right but out of scope for this PR, say so and propose a follow-up ticket as the verdict.
- When you cannot verify a claim, say so in the block. Do not guess.
- End each block with one question. When the host has a question tool with buttons, use it: "Agree", plus your second-best option.
- Talk back and forth until the user agrees. Then record the decision and go to the next thread. Do not ask "shall I continue".
- When two threads ask for the same change, say so and decide them together.

After the last thread, show a decision table:

```markdown
| # | Thread | Decision | Fix |
|---|---|---|---|
| 1 | client.ts:30 | Fix, reviewer's way | retry with backoff on timeout |
| 2 | orders.ts:12 | Don't fix | the value is never null here |
```

## 3. Make all agreed fixes

1. Make each fix exactly as agreed. When a fix turns out different from the agreement, stop and ask.
2. Use the `ai:writing-readable-code` skill for the code.
3. Run the project's tests, linter, and type check. Report a failure with its output. Do not draft replies while a check fails.
4. Make one commit per thread, so each reply can name its own commit. When one change answers two threads, one commit serves both. Follow the repo's commit-message rules.
5. Do not push yet.

## 4. Draft one reply per thread

Use the `ai:pr-reply` skill, steps 3 and 4 and its output format, for every thread with a fix. Its reply names the short commit hash and shows the changed lines.

A thread with no fix gets a reply too:

1. **Answer first:** you do not change it, in one sentence.
2. **Then the why:** the reason from the discussion, with the code or a source as proof.
3. For a follow-up ticket: the ticket link, or that you make one.

Every reply follows the `ai:pr-comment-style` rules and the language of the thread. Run the `humanizer` skill on each draft. A reply never asks the reviewer to resolve the thread, and never says that you resolved it.

Show all drafts in thread order. Ask the user to review them.

## 5. Push and post after the user's OK

1. After the user's OK, push the branch, so the commit hashes in the replies exist on the remote.
2. Post each thread reply as `ai:pr-reply` step 6 describes. Post a reply to a review body with `gh pr comment {n} --body-file reply.md`, and start it with a `>` quote of the request.
3. Report each posted reply with its `html_url`.
4. Leave every thread open. The reviewer resolves it.
