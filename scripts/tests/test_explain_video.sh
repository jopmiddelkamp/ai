#!/usr/bin/env bash
# render.mjs turns an HTML scene into an MP4 or a sheet of stills.
set -uo pipefail
. "$(dirname "$0")/lib.sh"

repo=$(cd "$(dirname "$0")/../.." && pwd)
render="$repo/skills/explain-with-video/render.mjs"
sandbox=$(mktemp -d "${TMPDIR:-/tmp}/aicfg.XXXXXX")
trap 'rm -rf "$sandbox"' EXIT

chrome=${CHROME_PATH:-/Applications/Google Chrome.app/Contents/MacOS/Google Chrome}
if ! command -v node >/dev/null 2>&1; then
  _pass "skipped: node is not installed"
  finish
fi

node "$render" >/dev/null 2>&1
assert_rc 2 $? "render.mjs without arguments shows its usage"

cat >"$sandbox/scene.html" <<'HTML'
<body><script>
  window.durationSeconds = 0.2;
  window.showFrame = (seconds) => { document.body.textContent = seconds; };
</script></body>
HTML

output=$(CHROME_PATH="$sandbox/no-chrome" node "$render" "$sandbox/scene.html" "$sandbox/none.mp4" 2>&1)
assert_rc 1 $? "render.mjs fails without Chrome"
assert_contains "$output" "set CHROME_PATH" "render.mjs says how to point it at Chrome"

if [ -x "$chrome" ] && command -v ffprobe >/dev/null 2>&1; then
  node "$render" "$sandbox/scene.html" "$sandbox/video.mp4" >/dev/null 2>&1
  assert_rc 0 $? "render.mjs renders a video"
  shape=$(ffprobe -v error -show_entries stream=width,height,nb_frames -of csv=p=0 "$sandbox/video.mp4" 2>/dev/null)
  assert_eq "1920,1080,6" "$shape" "the video is 1920x1080 with every frame"
  node "$render" "$sandbox/scene.html" "$sandbox/stills.jpg" 0 0.1 >/dev/null 2>&1
  assert_file "$sandbox/stills.jpg" "render.mjs writes a sheet of stills from a scene"
  node "$render" "$sandbox/video.mp4" "$sandbox/check.jpg" 0 0.1 >/dev/null 2>&1
  assert_file "$sandbox/check.jpg" "render.mjs writes a sheet of stills from an MP4"
else
  _pass "skipped the render checks: Chrome or ffmpeg is not installed"
fi

finish
