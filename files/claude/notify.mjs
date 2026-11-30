// Claude Code hook (Stop + Notification): Windows toast when Claude is done or needs you, but
// only if you are not already looking at the terminal (toast.ps1 decides that).
// Returns at once: the toast runs in a detached, hidden PowerShell so Claude never waits on it.
// Settings (`animals config`): notify = all | ask | off, notify-sound, language.
import fs from 'node:fs';
import path from 'node:path';
import { spawn } from 'node:child_process';
import { fileURLToPath } from 'node:url';

const here = path.dirname(fileURLToPath(import.meta.url));
let cfg = {};
try { cfg = JSON.parse(fs.readFileSync(path.join(here, '..', 'config.json'), 'utf8').replace(/^﻿/, '')) || {}; } catch {}
const mode = cfg.notify || 'all';
if (mode === 'off') process.exit(0);

let raw = '';
for await (const chunk of process.stdin) raw += chunk;
let input = {};
try { input = JSON.parse(raw || '{}'); } catch {}

const event = input.hook_event_name || process.argv[2] || 'Stop';
const project = path.basename(input.cwd || process.cwd()) || 'Claude';

// German or English, like Windows unless set
const lang = cfg.language === 'de' || cfg.language === 'en' ? cfg.language
  : (Intl.DateTimeFormat().resolvedOptions().locale || '').toLowerCase().startsWith('de') ? 'de' : 'en';
const T = {
  de: { done: 'Claude ist fertig', ask: 'Claude braucht dich', question: 'Rückfrage', ready: 'Antwort ist da.' },
  en: { done: 'Claude is done', ask: 'Claude needs you', question: 'Question', ready: 'The answer is ready.' },
}[lang];

// The last thing Claude said, as a one-line summary (from the hook input or the transcript tail).
function lastAssistantText() {
  if (typeof input.last_assistant_message === 'string') return input.last_assistant_message;
  try {
    const fd = fs.openSync(input.transcript_path, 'r');
    const size = fs.fstatSync(fd).size;
    const len = Math.min(size, 256 * 1024);
    const buf = Buffer.alloc(len);
    fs.readSync(fd, buf, 0, len, size - len);
    fs.closeSync(fd);
    const lines = buf.toString('utf8').split('\n').reverse();
    for (const l of lines) {
      try {
        const e = JSON.parse(l);
        if (e.type !== 'assistant') continue;
        const parts = (e.message?.content || []).filter((c) => c.type === 'text').map((c) => c.text);
        if (parts.length) return parts.join(' ');
      } catch {}
    }
  } catch {}
  return '';
}
const oneLine = (s, n) => {
  const t = String(s).replace(/```[\s\S]*?```/g, ' ').replace(/[*_`#>|]/g, '').replace(/\s+/g, ' ').trim();
  return t.length > n ? `${t.slice(0, n - 1)}…` : t;
};

let title, body, kind;
if (event === 'Notification') {
  const msg = input.message || '';
  // "waiting for your input" follows every finished turn a minute later: the Stop toast covered it
  if (/waiting for your input/i.test(msg) || input.notification_type === 'idle_prompt') process.exit(0);
  title = `${T.ask} · ${project}`;
  body = oneLine(msg || T.question, 200);
  kind = 'ask';
} else {
  if (input.stop_hook_active || mode === 'ask') process.exit(0);
  title = `${T.done} · ${project}`;
  body = oneLine(lastAssistantText() || T.ready, 180);
  kind = 'done';
}

const child = spawn('powershell.exe', ['-NoProfile', '-NonInteractive', '-ExecutionPolicy', 'Bypass', '-WindowStyle', 'Hidden',
  '-File', path.join(here, 'toast.ps1'), '-Title', title, '-Body', body, '-Kind', kind,
  '-Sound', cfg.notifySound === false ? '0' : '1'], { detached: true, stdio: 'ignore', windowsHide: true });
child.unref();
