// Claude Code status line: account · model · context · 5h/weekly usage (+ reset times) · folder
// Usage comes from the JSON Claude Code hands every status line on stdin (rate_limits; only
// present on Claude.ai subscriptions, after the first reply of a session).
// The numbers are also saved to ~/.claude/usage-live.json for the PowerShell prompt.
// Which parts show, their order and the colour thresholds are settings: `animals config`.
import fs from 'node:fs';
import os from 'node:os';
import path from 'node:path';
import { fileURLToPath, pathToFileURL } from 'node:url';

const here = path.dirname(fileURLToPath(import.meta.url));
const C ={ dim: '\x1b[2m', reset: '\x1b[0m', green: '\x1b[32m', yellow: '\x1b[33m', red: '\x1b[31m', cyan: '\x1b[36m' };
const readJson = (p) => { try { return JSON.parse(fs.readFileSync(p, 'utf8').replace(/^﻿/, '')); } catch { return null; } };

// your settings (only what differs from the defaults is in the file)
const cfg = readJson(path.join(here, '..', 'config.json')) || {};
const WARN = Number(cfg.warn) || 60;
const HOT = Number(cfg.hot) || 85;
const ALL_PARTS = ['account', 'model', 'context', '5h', 'week', 'folder'];
const wanted = Array.isArray(cfg.statusline) && cfg.statusline.length ? cfg.statusline : ALL_PARTS;
const pctColor = (p) => (p >= HOT ? C.red : p >= WARN ? C.yellow : C.green);

// resets_at arrives as epoch seconds (or an ISO string)
const toDate = (v) => (v == null ? null : typeof v === 'number' ? new Date(v * 1000) : new Date(v));
function resetText(v, withDay) {
  const d = toDate(v);
  if (!d || isNaN(d) || d <= Date.now()) return null;
  const hm = `${String(d.getHours()).padStart(2, '0')}:${String(d.getMinutes()).padStart(2, '0')}`;
  // weekday in your system language (Mo / Mon ...) when the reset is more than 20 h away
  const day = () => d.toLocaleDateString(undefined, { weekday: 'short' }).replace(/\.$/, '');
  return withDay && d - Date.now() > 20 * 3600 * 1000 ? `${day()} ${hm}` : hm;
}
const usage = (label, p, reset, withDay) => {
  if (p == null) return null;
  const r = resetText(reset, withDay);
  return `${label} ${pctColor(p)}${Math.round(p)}%${C.reset}${r ? `${C.dim} ↻ ${r}${C.reset}` : ''}`;
};

let raw = '';
for await (const chunk of process.stdin) raw += chunk;
let input = {};
try { input = JSON.parse(raw || '{}'); } catch {}
if (process.env.CLAUDE_STATUSLINE_DEBUG) {
  fs.writeFileSync(path.join(os.homedir(), '.claude', 'statusline-input.json'), JSON.stringify(input, null, 2));
}

const home = os.homedir();
const cfgDir = process.env.CLAUDE_CONFIG_DIR;
const acct = readJson(cfgDir ? path.join(cfgDir, '.claude.json') : path.join(home, '.claude.json'))?.oauthAccount || {};
const accountName = acct.emailAddress ? acct.emailAddress.split('@')[0] : acct.displayName || '?';

const rl = input.rate_limits || {};
let five = rl.five_hour?.used_percentage ?? rl.five_hour?.utilization;
let week = rl.seven_day?.used_percentage ?? rl.seven_day?.utilization;
let fiveReset = rl.five_hour?.resets_at;
let weekReset = rl.seven_day?.resets_at;
if (five != null || week != null) {
  // Hand the live numbers to the terminal prompt. Never let this break the status line.
  const out = path.join(home, '.claude', 'usage-live.json');
  const next = {
    at: Date.now(), account: accountName, accountUuid: acct.accountUuid || null,
    five: { percent: five, resetsAt: toDate(fiveReset)?.toISOString() ?? null },
    week: { percent: week, resetsAt: toDate(weekReset)?.toISOString() ?? null },
  };
  const prev = readJson(out);
  // One notification when a limit crosses the red threshold; the next one only after that
  // window has reset (remembered by its reset time). `animals set notify-usage off` stops it.
  next.alerted = { five: prev?.alerted?.five ?? null, week: prev?.alerted?.week ?? null };
  const alerts = [];
  if (cfg.notifyUsage !== false && cfg.notify !== 'off') {
    for (const [key, pct, reset] of [['five', five, fiveReset], ['week', week, weekReset]]) {
      const windowId = next[key].resetsAt || 'unknown';
      if (pct != null && pct >= HOT && next.alerted[key] !== windowId) {
        next.alerted[key] = windowId;
        alerts.push({ key, pct: Math.round(pct), reset: resetText(reset, key === 'week') });
      }
    }
  }
  // The status line runs several times a second while Claude works: only write when a number
  // changed, or every 30 s so the prompt can tell the data is fresh.
  const same = prev && Date.now() - prev.at < 30000 &&
    JSON.stringify({ ...prev, at: 0 }) === JSON.stringify({ ...next, at: 0 });
  if (!same) {
    const tmp = `${out}.${process.pid}.tmp`;
    let written = false;
    try {
      fs.mkdirSync(path.dirname(out), { recursive: true });
      fs.writeFileSync(tmp, JSON.stringify(next));
      fs.renameSync(tmp, out);   // atomic: the prompt never reads half a file
      written = true;
    } catch {
      try { fs.unlinkSync(tmp); } catch {}   // e.g. the prompt was reading right then: try again next time
    }
    // only once the "already told you" mark is safely on disk, so a failed write cannot repeat it
    if (written && alerts.length) {
      try {
        const { showToast, isGerman } = await import('./toast.mjs');   // loaded only in this rare case
        const de = isGerman(cfg);
        const a = alerts[alerts.length - 1];
        const what = a.key === 'five' ? (de ? '5-Stunden-Fenster' : '5-hour window') : (de ? 'Wochenlimit' : 'Weekly limit');
        showToast({
          title: de ? 'Claude-Limit fast erreicht' : 'Claude limit almost reached',
          body: `${what}: ${a.pct} %${a.reset ? (de ? ` · Reset ${a.reset}` : ` · resets ${a.reset}`) : ''}`,
          kind: 'usage', sound: cfg.notifySound !== false, always: true,
        });
      } catch {}
    }
  }
}

// No limits from Claude Code (before the first reply of a session): your own extension may know
// them from somewhere else. A file local.mjs next to this one is never touched by the installer
// or `animals update`; if it exports usageFallback({ account }), its answer
// { five, week, fiveReset, weekReset } is shown (not saved for the prompt).
if (five == null && week == null) {
  const local = path.join(here, 'local.mjs');
  if (fs.existsSync(local)) {
    try {
      const f = await (await import(pathToFileURL(local).href)).usageFallback?.({ account: acct });
      if (f) ({ five, week, fiveReset, weekReset } = f);
    } catch {}
  }
}

const cw = input.context_window || {};
const ctx = cw.used_percentage ?? (cw.current_usage && cw.context_window_size
  ? ((cw.current_usage.input_tokens || 0) + (cw.current_usage.cache_creation_input_tokens || 0) +
     (cw.current_usage.cache_read_input_tokens || 0)) / cw.context_window_size * 100
  : null);

const dir = input.workspace?.current_dir || input.cwd || '';
const part = {
  account: () => `${C.cyan}${accountName}${C.reset}`,
  model: () => [input.model?.display_name || input.model?.id, input.effort?.level, input.fast_mode ? 'fast' : null]
    .filter(Boolean).join(' '),
  context: () => (ctx == null ? null : `ctx ${pctColor(ctx)}${Math.round(ctx)}%${C.reset}`),
  '5h': () => usage('5h', five, fiveReset, false),
  week: () => usage('wk', week, weekReset, true),
  folder: () => (dir ? `${C.dim}${path.basename(dir) || dir}${C.reset}` : null),
};
const parts = wanted.map((name) => part[name]?.()).filter(Boolean);
process.stdout.write(parts.join(`${C.dim} · ${C.reset}`));
