---
name: explain-terms
description: "Explains the terms in the last answer that the user may not know, one plain sentence each. Use when the user does not know a word or concept from the last answer: '/explain-terms', 'what does X mean', 'what is a X', 'explain the terms', 'too much jargon', 'I don't know these words'. Not for re-explaining the whole answer; simplify-last-answer covers that."
metadata:
  optimized-for: "Claude Opus 5.6"
  optimized-on: "2026-12-24"
---

The user does not know some terms in the last answer. Explain them. Do not rewrite the answer.

- **Pick the terms.** If the user named terms, explain only those. Otherwise pick each domain term, abbreviation, tool name, and label in the last answer that a smart reader outside the field may not know.
- **One plain sentence each, at most 20 words.** Say what the term is and what it does in this answer. Use small words. Do not use another unexplained term in the explanation.
- **Stay inside the answer.** Explain the term as the last answer uses it. Do not search files or the web. Do not add advice, steps, warnings, or consequences that the last answer did not state.
- **Say when you are not sure.** If you cannot tell what a project-specific name is (a file, a gate, a script), its sentence says that. Do not guess. When you can tell what it is, do not list what the last answer leaves out about it.
- **Format:** a list, one term per line: `**term**: explanation.` Keep the term exactly as written.
- **Same language** as the last answer.

If this is the initial message of the conversation, say there is nothing to explain yet.
