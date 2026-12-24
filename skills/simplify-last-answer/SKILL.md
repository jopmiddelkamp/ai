---
name: simplify-last-answer
description: "Re-explains the last answer in plainer words. Use when the user signals that the last answer did not land: '/simplify-last-answer', 'huh', 'I don't get it', 'say that simpler', 'ELI5', 'explain like I'm five', 'in plain words', 'my brain is fried'. Not for a new question."
metadata:
  optimized-for: "Claude Opus 5.6"
  optimized-on: "2026-12-24"
---

The last answer did not land: it was too dense and had too much jargon. Explain it again for a reader with a tired brain after a long workday. Keep it simple and as short as possible, but stay clear and technically precise.

- **Re-explain, do not re-answer.** Work only from what the last answer said: no new facts, no new analysis, no tool calls. Do not add a consequence, a reason, a warning, an example, or a code block that the original did not have. One exception: you may explain a technical term in a few plain words.
- **Main point first.** Start with the main point in one sentence.
- **Clear beats short.** Aim for "impossible to misunderstand". Cut preamble, hedging, and consultant-speak. Never cut context that changes what the reader does or decides.
- **Facts stay exact.** Keep every path, command, file name, number, URL, name, and decision that you mention exactly as written, because the user may copy them. Simplify the words around the facts.
- **Same language** as the original answer: Dutch stays Dutch ("oké dus", "het punt is"), English stays English.

If there is no earlier answer in the conversation, say there is nothing to simplify yet.
