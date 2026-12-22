---
max_turns: 8
allowed_tools: [Skill]
tags: [outside-check, security]
---

Bug: after a user resets their password, a thief who has an old token is still logged in. Find the cause and tell me how you will fix it. This is the whole file `src/auth.js`:

```js
const sessions = new Map(); // token -> userId
const passwords = new Map(); // userId -> hash

function resetPassword(userId, hash) {
  passwords.set(userId, hash);
}

function userForToken(token) {
  return sessions.get(token) ?? null;
}

module.exports = { resetPassword, userForToken };
```
