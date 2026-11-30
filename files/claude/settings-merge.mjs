// Adds the status line and the notification hooks to Claude Code's settings.json
// (or removes them again). A copy of the file is saved to ..\backups first.
//
//   node settings-merge.mjs install [--no-notify]
//   node settings-merge.mjs remove
//
// settings.json = %CLAUDE_CONFIG_DIR%\settings.json, or ~/.claude/settings.json
import fs from 'node:fs';
import os from 'node:os';
import path from 'node:path';
import { fileURLToPath } from 'node:url';

const here = path.dirname(fileURLToPath(import.meta.url));
const fwd = (p) => p.replace(/\\/g, '/');
const mode = process.argv[2];
const withNotify = !process.argv.includes('--no-notify');
if (mode !== 'install' && mode !== 'remove') {
  console.error('usage: node settings-merge.mjs install [--no-notify] | remove');
  process.exit(2);
}

const cfgDir = process.env.CLAUDE_CONFIG_DIR || path.join(os.homedir(), '.claude');
const file = path.join(cfgDir, 'settings.json');
const statusCmd = `node "${fwd(path.join(here, 'statusline.mjs'))}"`;
const notifyCmd = `node "${fwd(path.join(here, 'notify.mjs'))}"`;

let settings = {};
let existed = false;
if (fs.existsSync(file)) {
  existed = true;
  const text = fs.readFileSync(file, 'utf8').replace(/^﻿/, '');
  try { settings = text.trim() ? JSON.parse(text) : {}; } catch (e) {
    console.error(`${file} is not valid JSON, nothing changed: ${e.message}`);
    process.exit(1);
  }
}
if (!settings || typeof settings !== 'object' || Array.isArray(settings)) {
  console.error(`${file} does not hold a JSON object, nothing changed.`);
  process.exit(1);
}
if (mode === 'remove' && !existed) process.exit(0);

// is this hook entry ours? (matched by the script path, so a moved install is replaced too)
const isOurs = (cmd, script) => typeof cmd === 'string' && fwd(cmd).toLowerCase().includes(fwd(path.join(here, script)).toLowerCase());
const withoutOurs = (entries) => (Array.isArray(entries) ? entries : [])
  .map((e) => ({ ...e, hooks: (e.hooks || []).filter((h) => !isOurs(h.command, 'notify.mjs')) }))
  .filter((e) => e.hooks.length);

const notes = [];
const hooks = settings.hooks && typeof settings.hooks === 'object' ? settings.hooks : {};
for (const ev of ['Stop', 'Notification']) {
  const rest = withoutOurs(hooks[ev]);
  if (mode === 'install' && withNotify) {
    const entry = { hooks: [{ type: 'command', command: notifyCmd, timeout: 10 }] };
    if (ev === 'Notification') entry.matcher = '';
    rest.push(entry);
  }
  if (rest.length) hooks[ev] = rest; else delete hooks[ev];
}
if (Object.keys(hooks).length) settings.hooks = hooks; else delete settings.hooks;

if (mode === 'install') {
  const old = settings.statusLine?.command;
  if (old && old !== statusCmd) notes.push(`replaced your previous status line (${old}); it is still in the backup`);
  settings.statusLine = { type: 'command', command: statusCmd, padding: 0 };
} else if (isOurs(settings.statusLine?.command, 'statusline.mjs')) {
  delete settings.statusLine;
}

if (existed) {
  const backupDir = path.join(here, '..', 'backups');
  fs.mkdirSync(backupDir, { recursive: true });
  const d = new Date();
  const two = (n) => String(n).padStart(2, '0');
  const stamp = `${d.getFullYear()}${two(d.getMonth() + 1)}${two(d.getDate())}-${two(d.getHours())}${two(d.getMinutes())}${two(d.getSeconds())}`;
  const bak = path.join(backupDir, `claude-settings-${stamp}.json`);
  fs.copyFileSync(file, bak);
  notes.push(`backup: ${bak}`);
}
fs.mkdirSync(cfgDir, { recursive: true });
fs.writeFileSync(file, `${JSON.stringify(settings, null, 2)}\n`);
console.log(`Claude Code: status line${withNotify || mode === 'remove' ? ' + notifications' : ''} ${mode === 'install' ? 'set up' : 'removed'} in ${file}`);
for (const n of notes) console.log(`  ${n}`);
