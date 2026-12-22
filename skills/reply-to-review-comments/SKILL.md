---
name: reply-to-review-comments
description: Use when the user wants to answer the review findings on a pull request they authored, thread by thread, on GitHub. Triggers on "reply to the review", "answer the PR comments", "draft replies for {name}", "respond to the review findings", "which review comments are acted on", and on Dutch requests such as "reageer op de review", "beantwoord de PR-comments", "schrijf reacties voor {naam}". Not for writing a new review or a single fresh comment; ai:write-review-comment covers that. Not for review comments that are not acted on yet and need a fix decision first; ai:address-review-comments covers that.
---

# Reply to review findings

This skill drafts one reply per review thread on a pull request (PR). It never posts without the user's OK.

Use the `ai:write-review-comment` skill for the language rules of every reply. This skill adds the workflow and the reply format.

## 1. Collect the threads

1. Find the PR: owner, repo, and number. Use `gh pr view --json number,url,headRefName` on the current branch, or the PR the user names.
2. Read the review threads with the GraphQL query in `ai:address-review-comments` step 1, item 2. The REST endpoint `pulls/{n}/comments` does not return the resolved state of a thread, so do not use it here.
3. Skip a thread where `isResolved` is `true`. The reviewer closed it on GitHub.
4. Skip a thread where the author of the last comment is `pullRequest.author.login`. That thread already has an answer from the PR author, and the reviewer did not write again after it. That answer can be a promise, such as "I will fix this". So list these threads for the user under "Answered by you, still open", so the user can add one.
5. Note each thread `id`, and the root comment `databaseId`, `url`, and author `__typename` from `root`. The `url` ends in `#discussion_r{id}`. Each reply heading links to it.

## 2. Sort each thread

Put each open thread in one group:

- **Acted on:** a commit on the branch already acts on the comment. Find it with `git log {base}..HEAD -- {path}` and `git show {sha}`.
- **Needs research:** the comment asks a question that the code or the docs must answer first.

When a thread fits neither group, for example the user disagrees and no commit exists, list it for the user and ask what to say.

## 3. Check every claim

Check each claim before it goes into a reply or a summary.

- Read the file or the commit: `git show {sha}:{path}`, `git show {sha} -- {path}`.
- Do not state earlier behavior or tool behavior without a source. Show the old version with `git show {sha}~1:{path}`.
- An outside fact comes from the vendor's own docs. Fetch the page and add the link.
- When you cannot verify a claim, leave it out and tell the user.

## 4. Draft one reply per acted-on thread

Write each reply in this order:

1. **Answer first.** Agree or not, and the short commit hash that acts on it, as `git rev-parse --short` prints it. Name every commit that acts on the comment. Examples: `Eens, aangepast in 4f2a9c1e0.`, `Klopt, gefixt in 4f2a9c1e0 en 8b1d03a7f.`
2. **Then the what and the why.** In a few short sentences: what the rule or code does now, and why. Answer the reviewer's own words: when they made a suggestion, say how you took it over. When you left part of it out, say which part and why.
3. **One snippet per changed spot.** Put one lead-in sentence before a snippet when the reply has more than one, so the reader knows why it is there. Above each snippet, put the full repo path and the start line in bold, for example `**.claude/rules/boy-scout.md:3:**`.
   - Each snippet is one unbroken range, copied from the real diff or file. Never skip lines. You may cut the end of one long context line with `...`.
   - Take the line number from the `@@ -a,b +c,d @@` hunk header (the start line is `c`, then count down) or from the file with `grep -n`. Never guess it.
   - Use a `diff` block for a change. Use a `markdown` block, or the file's own language, for a plain excerpt of the new state.
   - Show only the lines that answer the comment. Leave out the rest of the diff.
4. **Side effects last.** Name anything the reviewer should know, such as other rule files that changed to stay consistent, and why. Example: `Ook .claude/rules/testing.md is hierop aangepast. Anders sprak die regel de nieuwe regel tegen.`

More rules:

- Write in the language of the thread.
- In Dutch: Dutch grammar with English technical terms, as `ai:write-review-comment` describes.
- An outside fact gets an inline link to the vendor's own docs: `([bron](url))` in Dutch, `([source](url))` in English.
- When the thread holds more than one comment from the reviewer, and you answer a later one, start with a `>` quote of the sentence you answer.
- A reply to an acted-on thread needs no merge-decision line. Step 6 says who resolves the thread.

Run the `humanizer` skill on each draft before you output it. If that skill is not available, say so once and go on without it.

### Output format

Give each reply a heading that links to the thread. Put the reply in its own block with four backticks, so the inner code fences survive. This wins over the one-block rule in `ai:write-review-comment`.

`````markdown
### [src/api/client.ts:30, Sam: retry](https://github.com/{owner}/{repo}/pull/{n}#discussion_r{id})

````text
Goed punt, aangepast in 4f2a9c1e0. De client doet nu een retry met backoff, en alleen op een timeout:

**src/api/client.ts:30:**
```diff
 export async function fetchProfile(id: string) {
-  return http.get(`/profile/${id}`);
+  return withRetry(() => http.get(`/profile/${id}`), {
+    retries: 3,
+    retryOn: isTimeout,
+  });
 }
```

Een 4xx-response krijgt geen retry, want die geeft bij een tweede request dezelfde fout. Ook `src/api/orders.ts` gebruikt nu `withRetry`. Anders deden de twee clients het verschillend.
````
`````

## 5. Summarize each thread that needs research

Write a short summary for the user, not a reply. Use this order:

1. The conclusion, in one or two sentences.
2. The findings, each with a numbered source link `[n]`.
3. A recommendation: what to change, or what to answer.

Number the sources at the end.

When the user picks an answer, and a commit acts on it, the thread is acted on. Draft its reply as in step 4, with the sources as inline links.

## 6. Post only after the user's OK

Never post anything without the user's explicit OK in chat. An OK covers only the replies it names.

After the OK, post each reply in its own thread:

```bash
gh api -X POST repos/{owner}/{repo}/pulls/{n}/comments/{root_id}/replies -F body=@reply.md
```

- `{root_id}` must be the root comment id. GitHub does not support a reply to a reply.
- Post the raw reply text, without the four-backtick fence and the heading.
- Report each posted reply with its `html_url`.

Then resolve each thread whose root comment author has `__typename` `Bot`, such as Copilot (`copilot-pull-request-reviewer`). A bot never resolves its own thread. Use the thread `id` from the GraphQL query:

```bash
gh api graphql -F id={thread_id} -f query='mutation($id:ID!){resolveReviewThread(input:{threadId:$id}){thread{isResolved}}}'
```

Never resolve or hide a thread that a person opened. That person resolves it after reading the reply.
