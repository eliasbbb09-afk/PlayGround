#!/usr/bin/env bash
set -euo pipefail

: "${CAPTURE_URL:?Set CAPTURE_URL to the exact preview URL}"
: "${CAPTURE_DIR:?Set CAPTURE_DIR to the evidence output directory}"
RUNTIME_DIR="${RUNTIME_DIR:-/home/runner/work/_temp/omgithub-runtime}"
export CAPTURE_URL CAPTURE_DIR RUNTIME_DIR

/usr/bin/time -p mkdir -p "$CAPTURE_DIR"
/usr/bin/time -p node --input-type=module <<'NODE'
import { createRequire } from 'node:module';
import { readFileSync } from 'node:fs';
import { join } from 'node:path';

const runtime = join(process.env.HOME, '.local/share/omgithub-playwright');
const require = createRequire(join(runtime, 'package.json'));
let chromium;
try {
  ({ chromium } = require('playwright'));
} catch (error) {
  console.error(`Playwright is unavailable: ${error.message}`);
  process.exit(75);
}

const configPath = join(runtime, process.platform === 'darwin' ? 'metal.json' : 'linux.json');
let config;
try {
  config = JSON.parse(readFileSync(configPath, 'utf8'));
} catch (error) {
  console.error(`Browser configuration is unavailable: ${error.message}`);
  process.exit(75);
}
if (process.platform === 'linux') {
  try { process.env.DISPLAY ||= ':' + readFileSync(join(runtime, 'display'), 'utf8').trim(); }
  catch (error) { console.error(`Browser display is unavailable: ${error.message}`); process.exit(75); }
}

const url = process.env.CAPTURE_URL;
const output = process.env.CAPTURE_DIR;
let browser;
let exitCode = 0;
const timed = async (label, action) => {
  const start = process.hrtime.bigint();
  try { return await action(); }
  finally { console.log(`${label}: ${(Number(process.hrtime.bigint() - start) / 1e9).toFixed(3)}s`); }
};

try {
  browser = await timed('browser launch', () => chromium.launch({ ...config.browser.launchOptions, timeout: 30000 }));
  for (const [name, width, height] of [['desktop', 1280, 800], ['mobile', 390, 844]]) {
    const page = await timed(`${name} page create`, () => browser.newPage({ viewport: { width, height }, deviceScaleFactor: 1 }));
    page.setDefaultTimeout(30000);
    const defects = [];
    page.on('pageerror', error => defects.push(`Page error: ${error.message}`));
    page.on('response', response => {
      try {
        if (response.status() >= 400 && new URL(response.url()).origin === new URL(url).origin) {
          defects.push(`HTTP ${response.status()}: ${response.url()}`);
        }
      } catch {}
    });

    let response;
    try {
      response = await timed(`${name} navigation`, () => page.goto(url, { waitUntil: 'load', timeout: 45000 }));
    } catch (error) {
      console.error(`Temporary browser/navigation failure: ${error.message}`);
      exitCode = 75;
      await page.close().catch(() => {});
      break;
    }
    if (!response) {
      console.error(`${name}: navigation returned no response`);
      exitCode = 75;
      await page.close().catch(() => {});
      break;
    }
    if (response.status() >= 500) {
      console.error(`${name}: preview returned temporary HTTP ${response.status()}`);
      exitCode = 75;
      await page.close().catch(() => {});
      break;
    }
    if (!response.ok()) defects.push(`Preview returned HTTP ${response.status()}`);

    try {
      await timed(`${name} render wait`, async () => {
        await page.locator('body').waitFor({ state: 'visible' });
        await page.waitForFunction(() => document.fonts.status === 'loaded');
        await page.waitForFunction(() => {
          const body = document.body;
          if (!body) return false;
          if (body.innerText.trim().length) return true;
          return [...body.querySelectorAll('canvas,svg,img,video,iframe')].some(element => {
            const rect = element.getBoundingClientRect();
            return rect.width > 0 && rect.height > 0;
          });
        }, { timeout: 15000 });
        await page.waitForTimeout(500);
      });
    } catch (error) {
      console.error(`${name}: page did not render visible content: ${error.message}`);
      if (error.name === 'TimeoutError') {
        defects.push('Visible content did not render before timeout');
        exitCode = 1;
      } else {
        exitCode = 75;
        await page.close().catch(() => {});
        break;
      }
    }

    if (defects.length) {
      console.error(`${name}: rendering defects: ${defects.join('; ')}`);
      exitCode = 1;
    }
    try {
      await timed(`${name} screenshot`, () => page.screenshot({ path: join(output, `final-${name}.png`), fullPage: true, timeout: 30000 }));
    } catch (error) {
      console.error(`${name}: screenshot failed: ${error.message}`);
      exitCode = error.name === 'TimeoutError' || !browser.isConnected() ? 75 : 1;
      await page.close().catch(() => {});
      break;
    }
    await timed(`${name} page close`, () => page.close());
  }
} catch (error) {
  console.error(`Browser/capture failure: ${error.message}`);
  exitCode ||= 75;
} finally {
  if (browser) {
    try { await timed('browser close', () => browser.close()); }
    catch (error) { console.error(`Browser cleanup failed: ${error.message}`); exitCode ||= 75; }
  }
}
process.exitCode = exitCode;
NODE
