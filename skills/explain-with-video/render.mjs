// Renders an HTML scene to a 1920x1080 MP4, or a scene or MP4 to one sheet of still frames.
//
//   node render.mjs scene.html video.mp4
//   node render.mjs scene.html stills.jpg 1.5 6 20
//   node render.mjs video.mp4 stills.jpg 1.5 6 20
//
// The scene sets window.durationSeconds and window.showFrame(seconds). showFrame draws
// the exact picture for that time. Several pages render at once, so the calls do not
// arrive in time order. Needs Chrome (or CHROME_PATH), ffmpeg, and Node 22 or newer.
import { execFileSync, spawn } from 'node:child_process';
import { mkdirSync, mkdtempSync, rmSync, writeFileSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { dirname, join, resolve } from 'node:path';
import { setTimeout as sleep } from 'node:timers/promises';
import { pathToFileURL } from 'node:url';

const FRAMES_PER_SECOND = 30;
// Measured on a 10-core Mac: 6 pages render faster than 4 or 8.
const PAGE_COUNT = 6;
const LOAD_TIMEOUT_MS = 15_000;
const CHROME_PATH = process.env.CHROME_PATH
  ?? '/Applications/Google Chrome.app/Contents/MacOS/Google Chrome';

const [inputPath, outputPath, ...stillArguments] = process.argv.slice(2);
const stillTimes = stillArguments.map(Number);
const isVideoInput = inputPath?.endsWith('.mp4');
const hasValidArguments = inputPath && outputPath && !stillTimes.some(Number.isNaN);
if (!hasValidArguments || (isVideoInput && stillTimes.length === 0)) {
  console.error('usage: node render.mjs <scene.html> <video.mp4>');
  console.error('       node render.mjs <scene.html | video.mp4> <stills.jpg> <seconds ...>');
  process.exit(2);
}

const workFolder = mkdtempSync(join(tmpdir(), 'explain-with-video-'));
try {
  mkdirSync(dirname(resolve(outputPath)), { recursive: true });
  if (isVideoInput) {
    extractVideoStills();
  } else {
    await renderScene();
  }
  console.log(`wrote ${resolve(outputPath)}`);
} catch (error) {
  console.error(error.message);
  process.exitCode = 1;
} finally {
  rmSync(workFolder, { recursive: true, force: true, maxRetries: 5 });
}

function extractVideoStills() {
  for (const [index, seconds] of stillTimes.entries()) {
    runFfmpeg(['-ss', String(seconds), '-i', resolve(inputPath), '-frames:v', '1', framePath(index)]);
  }
  joinStills();
}

async function renderScene() {
  const chrome = spawn(CHROME_PATH, [
    '--headless=new',
    '--remote-debugging-port=0',
    `--user-data-dir=${join(workFolder, 'profile')}`,
    '--allow-file-access-from-files',
    '--hide-scrollbars',
    '--no-first-run',
  ]);
  try {
    const send = await connectToChrome(chrome);
    if (stillTimes.length > 0) {
      await renderStills(send);
    } else {
      await renderVideo(send);
    }
  } finally {
    await stopChrome(chrome);
  }
}

async function renderStills(send) {
  const page = await openScene(send);
  for (const [index, seconds] of stillTimes.entries()) {
    await captureFrame(page, seconds, index);
  }
  joinStills();
}

function joinStills() {
  const rowCount = Math.ceil(stillTimes.length / 2);
  runFfmpeg([
    '-i', framePattern(), '-vf', `scale=960:-1,tile=2x${rowCount}:padding=8`,
    '-frames:v', '1', resolve(outputPath),
  ]);
}

async function renderVideo(send) {
  const pages = await Promise.all(Array.from({ length: PAGE_COUNT }, () => openScene(send)));
  const frameCount = Math.round(await pages[0].evaluate('window.durationSeconds') * FRAMES_PER_SECOND);

  const framesPerReport = Math.ceil(frameCount / 4);
  await Promise.all(pages.map(async (page, pageIndex) => {
    for (let frame = pageIndex; frame < frameCount; frame += PAGE_COUNT) {
      await captureFrame(page, frame / FRAMES_PER_SECOND, frame);
      if (frame % framesPerReport === 0) console.log(`frame ${frame} of ${frameCount}`);
    }
  }));

  // JPEG frames use the full color range. Players expect the limited range (tv, bt709) in an MP4.
  runFfmpeg([
    '-framerate', String(FRAMES_PER_SECOND), '-i', framePattern(),
    '-vf', 'scale=out_range=tv:out_color_matrix=bt709,format=yuv420p',
    '-colorspace', 'bt709', '-color_primaries', 'bt709', '-color_trc', 'bt709',
    '-c:v', 'libx264', '-crf', '23', '-movflags', '+faststart', resolve(outputPath),
  ]);
}

async function captureFrame(page, seconds, frame) {
  await page.evaluate(`window.showFrame(${seconds})`);
  const { data: jpegBase64 } = await page.send('Page.captureScreenshot', { format: 'jpeg', quality: 95 });
  writeFileSync(framePath(frame), jpegBase64, 'base64');
}

function framePath(frame) {
  return join(workFolder, `${String(frame).padStart(5, '0')}.jpg`);
}

function framePattern() {
  return join(workFolder, '%05d.jpg');
}

function runFfmpeg(options) {
  execFileSync('ffmpeg', ['-y', '-v', 'error', ...options], { stdio: 'inherit' });
}

async function openScene(send) {
  const { targetId } = await send('Target.createTarget', { url: pathToFileURL(resolve(inputPath)).href });
  const { sessionId } = await send('Target.attachToTarget', { targetId, flatten: true });
  const page = {
    send: (method, parameters) => send(method, parameters, sessionId),
    evaluate: (expression) => evaluate(page, expression),
  };

  await page.send('Runtime.enable');
  await page.send('Emulation.setDeviceMetricsOverride', {
    width: 1920, height: 1080, deviceScaleFactor: 1, mobile: false,
  });
  await waitForScene(page);
  // A font that only a canvas uses does not load by itself.
  await page.evaluate('Promise.all([...document.fonts].map((font) => font.load())).then(() => true)');
  return page;
}

async function waitForScene(page) {
  const isReady = 'document.readyState === "complete"'
    + ' && typeof window.showFrame === "function" && window.durationSeconds > 0';
  const deadline = Date.now() + LOAD_TIMEOUT_MS;
  while (!await page.evaluate(isReady)) {
    if (Date.now() > deadline) {
      throw new Error(`${inputPath} did not set window.showFrame and window.durationSeconds`);
    }
    await sleep(50);
  }
}

async function evaluate(page, expression) {
  const { result, exceptionDetails } = await page.send('Runtime.evaluate', {
    expression, awaitPromise: true, returnByValue: true,
  });
  if (exceptionDetails) {
    throw new Error(`${expression}: ${describeException(exceptionDetails)}`);
  }
  return result.value;
}

function describeException({ exception, text }) {
  return exception?.description ?? text;
}

async function connectToChrome(chrome) {
  const socket = new WebSocket(await readDebuggerUrl(chrome));
  await new Promise((onOpen, onError) => {
    socket.onopen = onOpen;
    socket.onerror = () => onError(new Error('could not connect to Chrome'));
  });

  const pendingCalls = new Map();
  socket.onmessage = ({ data }) => {
    const message = JSON.parse(data);
    if (message.method === 'Runtime.exceptionThrown') {
      console.error(`scene error: ${describeException(message.params.exceptionDetails)}`);
    }
    const call = pendingCalls.get(message.id);
    if (!call) return;

    pendingCalls.delete(message.id);
    if (message.error) {
      call.reject(new Error(message.error.message));
    } else {
      call.resolve(message.result);
    }
  };

  let lastCallId = 0;
  return function send(method, params = {}, sessionId = undefined) {
    lastCallId += 1;
    const id = lastCallId;
    return new Promise((onResult, onError) => {
      pendingCalls.set(id, { resolve: onResult, reject: onError });
      socket.send(JSON.stringify({ id, method, params, sessionId }));
    });
  };
}

function readDebuggerUrl(chrome) {
  return new Promise((onUrl, onError) => {
    let chromeLog = '';
    chrome.stderr.on('data', (chunk) => {
      chromeLog += chunk;
      const url = chromeLog.match(/DevTools listening on (ws:\S+)/)?.[1];
      if (url) onUrl(url);
    });
    chrome.on('error', () => onError(new Error(`Chrome not found at ${CHROME_PATH}; set CHROME_PATH`)));
    chrome.on('exit', () => onError(new Error(`Chrome stopped before it was ready:\n${chromeLog}`)));
  });
}

async function stopChrome(chrome) {
  const isRunning = chrome.pid !== undefined && chrome.exitCode === null;
  if (!isRunning) return;

  const hasExited = new Promise((onExit) => chrome.once('exit', onExit));
  chrome.kill();
  await hasExited;
}
