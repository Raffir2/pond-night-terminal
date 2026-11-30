// Claude Code status line: account · model · context · 5h/weekly usage (+ reset times) · folder
// Usage comes from the JSON Claude Code hands every status line on stdin (rate_limits; only
// present on Claude.ai subscriptions, after the first reply of a session).
// The numbers are also saved to ~/.claude/usage-live.json for the PowerShell prompt.
import fs from 'node:fs';
import os from 'node:os';
import path from 'node:path';

const C = { dim: '\x1b[2m', reset: '\x1b[0m', green: '\x1b[32m', yellow: '\x1b[33m', red: '\x1b[31m', cyan: '\x1b[36m' };
const readJson = (p) => { try { return JSON.parse(fs.readFileSync(p, 'utf8')); } catch { return null; } };
const pctColor = (p) => (p >= 85 ? C.red : p >= 60 ? C.yellow : C.green);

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
const ctxPart = (p) => (p == null ? null : `ctx ${pctColor(p)}${Math.round(p)}%${C.reset}`);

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
const five = rl.five_hour?.used_percentage ?? rl.five_hour?.utilization;
const week = rl.seven_day?.used_percentage ?? rl.seven_day?.utilization;
const fiveReset = rl.five_hour?.resets_at;
const weekReset = rl.seven_day?.resets_at;
if (five != null || week != null) {
  // hand the live numbers to the terminal prompt (atomic write; never let this break the status line)
  try {
    const out = path.join(home, '.claude', 'usage-live.json');
    fs.mkdirSync(path.dirname(out), { recursive: true });
    const tmp = `${out}.${process.pid}.tmp`;
    fs.writeFileSync(tmp, JSON.stringify({
      at: Date.now(), account: accountName, accountUuid: acct.accountUuid || null,
      five: { percent: five, resetsAt: toDate(fiveReset)?.toISOString() ?? null },
      week: { percent: week, resetsAt: toDate(weekReset)?.toISOString() ?? null },
    }));
    fs.renameSync(tmp, out);
  } catch {}
}

const cw = input.context_window || {};
const ctx = cw.used_percentage ?? (cw.current_usage && cw.context_window_size
  ? ((cw.current_usage.input_tokens || 0) + (cw.current_usage.cache_creation_input_tokens || 0) +
     (cw.current_usage.cache_read_input_tokens || 0)) / cw.context_window_size * 100
  : null);

const dir = input.workspace?.current_dir || input.cwd || '';
const parts = [
  `${C.cyan}${accountName}${C.reset}`,
  [input.model?.display_name || input.model?.id, input.effort?.level, input.fast_mode ? 'fast' : null]
    .filter(Boolean).join(' '),
  ctxPart(ctx),
  usage('5h', five, fiveReset, false),
  usage('wk', week, weekReset, true),
  dir ? `${C.dim}${path.basename(dir) || dir}${C.reset}` : null,
].filter(Boolean);
process.stdout.write(parts.join(`${C.dim} · ${C.reset}`));
