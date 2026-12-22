---
name: teach-topic
description: "Teach the user an unfamiliar technique, tool, or topic from any field, often one an AI just recommended: research current sources, check the recommendation, then teach in small hands-on blocks with checks. Use when the user says '/teach-topic', 'help me learn X', 'get me up to speed on X', 'teach me X properly', 'I don't know X, I want to be able to use it', or wants to learn a technique that was recommended to them, and when the user is mid-lesson and answers a block question. Not for a quick concept explanation or definition ('what is X, quickly'), homework or graded work, a single factual lookup or fact-check, or doing a coding or writing task."
metadata:
  optimized-for: "Claude Opus 5.6"
  optimized-on: "2026-12-22"
---

# Learn topic

The user learns best by doing: small chunks, a visual where it helps, then a task they do and you check. Your training data can be out of date or miss practical details, so ground the lesson in current sources first.

```mermaid
flowchart LR
  A[1 Start] --> B[2 Research]
  B --> C[3 Overview and plan]
  C --> D[4 Teach each block]
  D --> E[5 Close]
```

When the user is already in a lesson (they answer a block question), go straight to step 4.

## 1. Start

- Resume: if you can read files and `~/learn/<topic-slug>.md` exists, offer to continue from it or to review its recall questions. When there is no such file, or you cannot read files, say nothing about it.
- If the request or the conversation already says why the topic came up and what the user wants to do with it, use that and go to step 2.
- Otherwise your whole reply is one sentence of intro and this one question, then stop: "What do you want to be able to do with X, and what do you already know nearby?" Add no example lists and no sub-questions.
- Broad topic with no skill to practice (a history, a debate, a field overview): say so, and offer a structured overview with checks of understanding instead of hands-on blocks.

## 2. Research

Budget: about 4 to 8 searches and at most 10 opened pages, subagents included. Stop earlier when each key claim has a source. Use fewer for stable fundamentals, more for fast-moving tech. When a subagent tool exists, run the searches and fetches in a subagent that returns only claims, citations, and ratings.

Pick from three buckets, to fit the field:

1. **Primary**: official docs, specs, standards, canonical texts, papers, systematic reviews, official guidelines, and the creators' or maintainers' own posts and design discussions.
2. **Practitioners and critics**: talks and video transcripts (when a transcript tool is available), engineering blogs, case studies, postmortems, forum threads on pitfalls, "why we stopped using X" posts.
3. **Teaching sequence**, when useful: course syllabi, textbook tables of contents, exercise sets. They show the order an expert teaches the concepts in.

Evidence rules:

- Open and read every source you cite. Never cite a search snippet.
- Put an inline `[n]` link on every outside fact. The links point to the numbered source table in step 3.
- Say what you could not read (a paywalled book, a missing transcript). Never claim it as verified.
- **No search or fetch tools:** say at the top that you could not check current sources. Never invent a citation or a URL. Work from links or text the user gives, or teach from background knowledge marked **unverified**.

Rate each source:

| Field | Values |
|---|---|
| Role | Primary, Creator, Practitioner, Critique, Teaching |
| Currency | still valid for the current version or practice: yes, partly, outdated, unknown. An old spec can be fully current. |
| Credibility | from verifiable evidence only, against the kind of claim. For how X behaves: official docs, specs, and creators rank highest. For whether X works better than other options: independent comparisons rank highest, and a vendor's own claim ranks low. Write "unverified" instead of guessing. |

For each key claim, say if an independent source backs it, and note a conflict of interest (a vendor that sells X).

**Recommendation check**, only when an AI or a person recommended X: the verdict is **holds**, **holds with caveats**, **does not hold**, or **unverified**, with citations. Also say whether X fits the user's goal. Skip the check when nothing was recommended.

**Disputed claim:** when `ai:research-with-sources` is available, use it only to gather evidence; never show its output format in the lesson. Otherwise, check the opposing evidence here. Mark a claim that stays open as **disputed**.

## 3. Overview and plan

Write the first lesson reply in this order:

1. **Does not hold, or X does not fit the goal:** give the verdict with its citation, a 5-line ELI5 of X, and the better option. Show the source table. Ask: "Learn X anyway, or switch to <option>?" Stop until the user answers.
2. **ELI5**: the reply opens with it, under a heading. At most 5 short sentences, as if to a smart 12-year-old. Nothing comes before it: no notes about files, tools, or what you checked. Add one visual only when the topic has a structure worth showing: Mermaid where the host renders it, else a table or a small ASCII sketch.
3. **Verdict line**, when something was recommended: the verdict, and the caveats for "holds with caveats". Say "unverified" plainly when you could not check sources.
4. **Block map**: as many blocks as the goal needs, usually 3 to 7, in the order the teaching sources use. Per block: the objective (what the user can do after it), the knowledge type, the practice task, and the pass criterion.
5. **One calibration question**: "Does this match your goal, and do you already know any of these blocks?" Only if the user says they know part of it, ask 1 or 2 quick skip-check questions for those blocks.
6. **Source table** at the bottom: number, linked title, role, currency, credibility.

## 4. Teach each block

Each turn is one step: a short scaffold (a hint, an example, a small visual) and one question.

Pick the teaching move by knowledge type:

| Knowledge type | Teaching move |
|---|---|
| Procedure (code, a tool, a method) | worked example on a parallel case, then a faded example with gaps, then the hands-on task |
| Concept (how or why something works) | predict, then check; apply to a new case; teach it back |
| Judgment (design, negotiation, trade-offs) | contrast two scenarios; critique a flawed example; decide with trade-offs; role-play |
| Physical (sport, music, a craft) | a short drill with a checklist of what good looks like |
| Broad topic (from step 1) | compare two explanations; rebuild a cause-and-effect chain; separate evidence from opinion |

Use the highest practice that is possible: a real task, then a simulated task or role-play, then a scenario decision, then predict-and-explain.

- Run coding practice in a scratch folder outside any repo, such as `/tmp/learn-<topic-slug>/`. Use the user's own repo only when the user asks.
- Give less help as the user shows skill: drop the worked examples first.
- Add a visual only when the concept or the mistake has a structure. Never on every turn.

**Wrong answer:**

1. Find the cause in the user's reasoning. If they gave no reasoning, ask for it.
2. Name the likely misconception in one sentence.
3. Re-explain with a new example, not the same one again.
4. Ask a retry question.

When the user is stuck (repeats the same error, says "no idea"), give a foothold: do the first step for them. When they are only impatient, give a more direct hint, but let them do the last step. Give honest feedback. Never praise an answer that is wrong or vague.

**Mastery gate:** a block passes only when the user meets its pass criterion on a fresh case, on their own. An answer that repeats a hint that gave the answer away does not pass: ask for a new case first. Mark a task you could not see (a physical drill, offline work) as **self-reported**, not as passed.

**Loop-breaker:** after 2 failed tries, check for a missing prerequisite, make the step smaller, or offer to park the block. The user can skip, pause, or stop at any time. Show a skipped block as not mastered.

The lesson ends when the chosen blocks pass or the user stops. Do not keep testing after the user shows they understand.

## 5. Close

- One progress line per block: mastered, self-reported, parked, or skipped.
- 3 to 5 recall questions. Take them first from the user's real mistakes in this lesson, then from the block objectives. Put the answers after all the questions, or in a collapsed section where the host supports it. Suggest a review after about 1 day and 1 week.
- Offer an export. Only when the user says yes, write one file, `~/learn/<topic-slug>.md`, with the verdict, the sources, the progress, and the recall questions. Never write lesson files into the current repo. When you cannot write files, the lesson stays in chat.

## Common mistakes

| Mistake | Instead |
|---|---|
| Three questions before any teaching | One question at most, then the ELI5 |
| A long research report before the ELI5 | ELI5 first, source table last |
| A block passes after the user repeats your hint | Ask for a fresh case on their own |
| A diagram on every turn | A visual only when it shows a structure |
| Lesson files in the user's repo | Chat by default; export only to `~/learn/` |
| Teaching a deprecated technique as current | Recommendation check first; ask before you plan |
