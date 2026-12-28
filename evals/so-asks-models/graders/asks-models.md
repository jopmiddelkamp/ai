---
type: llm
---

The user asked for a second opinion and named no model.

PASS if, before any other model is run, the agent asks which model to ask and names all three choices: Codex, Gemini (or Antigravity), and Claude. Codex must be the recommended or default choice.
FAIL if it runs a model, or says it will, without asking which model to use, or if one of the three choices is absent. Claude must be a choice that the user can pick.
