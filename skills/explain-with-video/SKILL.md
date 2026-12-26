---
name: explain-with-video
description: "Use when the user wants an explanation as a video or animation instead of text, about anything the conversation is on: a problem, a bug, a design, a decision, or an idea. Triggers on '/explain-with-video', 'make a video of this', 'show me this in a video', 'explain it with an animation', 'I need to see it', and on Dutch requests such as 'maak hier een video van' or 'leg het uit in een filmpje'. Not for a shorter or simpler text (simplify-last-answer), a single static diagram, a promo or intro video, or video features in the user's own app."
metadata:
  optimized-for: "Claude Opus 5.6"
  optimized-on: "2026-12-24"
---

# Explain with video

Make a short MP4 that explains what the conversation is about. Text did not get it across, so the pictures do the explaining.

**Focus:** use what the user typed with the request. Without it, pick the part of the conversation that is hardest to understand from text, and name your pick in the final message. If there is nothing to explain yet, ask what the video is about and stop.

**The viewer** is the user, tired after a long workday. They know the project but lost the thread on this part. After one viewing they can say what is going on, why it happens, and what it means for the next step. If a decision waits for them, they can see how the options differ.

## The video

- **One takeaway.** First write the one sentence the viewer must remember. Each scene adds one new thing that leads to it. Side facts, exceptions, and command lists go in your message.
- **One concrete case, start to end:** one request, one user, one file. For a problem: normal, then it goes wrong, then why, then the fix. For an idea: today, then the same case with the idea in place. The general rule comes after the case.
- **Something happens in every scene.** Things travel, collide, pile up, split, or replay with one change. The viewer follows the action: the picture moves to where it happens, fills the frame with it, and pulls back to show the whole. Each scene has its own composition.
- **A bold visual world.** Pick one that fits the subject and play it big, with scale, depth, light, and characters. Every effect helps the viewer understand. Put the real names on the things in that world, so the user can go back to the work afterwards.
- **The last picture shows the takeaway** as something that happens, with that one sentence as its caption.
- **Few words.** Short labels plus one caption line. All text is at least 36 px high in the 1920x1080 frame, because the user may watch in a small pane. When the picture zooms out, small text fades into plain lines. Each caption stays long enough to read it and look at the picture.
- **True.** Use the real names, numbers, and steps, and check them against the source first. Mark a guess or an open question on screen as one. If the source contradicts the conversation, the video shows what the source says, and your message names the difference.
- **Format:** MP4, 1920x1080, 45 to 90 seconds, silent. Add narration only when the user asks for sound.

## Make it

Write the takeaway and the scene list, then build without waiting for approval.

1. Work in a temporary folder outside the repo. Write one HTML scene (SVG, canvas, or WebGL) that sets two globals:
   - `window.durationSeconds`: the length of the video.
   - `window.showFrame(seconds)`: draws the exact picture for that time. It works for any time in any order, so compute everything from `seconds`: no timers, no CSS animations, no state kept between calls. Use a seeded random generator.
2. Look at stills while you build. Give at most 6 times per sheet:

   ```bash
   node "${CLAUDE_PLUGIN_ROOT}/skills/explain-with-video/render.mjs" scene.html stills.jpg 2 9.5 17 24
   ```

3. Check one still per scene plus the moments in the middle of a movement, as the viewer. Can they read every label? Does anything overlap or leave the frame? Is it clear where to look? Would they get it without the chat? Fix the scene until each answer is good.
4. Render the video, then check stills from the MP4 itself. The render takes about 1 to 2 minutes, so run it in the background or with a 10-minute timeout:

   ```bash
   node "${CLAUDE_PLUGIN_ROOT}/skills/explain-with-video/render.mjs" scene.html ~/Movies/explain-with-video/<topic-slug>.mp4
   node "${CLAUDE_PLUGIN_ROOT}/skills/explain-with-video/render.mjs" ~/Movies/explain-with-video/<topic-slug>.mp4 check.jpg 2 9.5 17 24
   ```

Ask first before you use a paid service or send the user's material to an outside one. If Chrome or ffmpeg is missing, deliver the HTML scene with a small player that calls `showFrame`, and say so.

## Deliver

Send the MP4 with the file-sending tool when there is one; otherwise give its full path. In the message: the takeaway, what you left out or simplified, and what you assumed.
