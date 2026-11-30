// Claude Code hook (Stop + Notification): Windows toast with sound when Claude is done or needs
// you, but only if you are not already looking at the terminal (toast.ps1 decides that).
// Returns at once: the toast runs in a detached, hidden PowerShell so Claude never waits on it.
import fs from 'node:fs';
import path from 'node:path';
import { spawn } from 'node:child_process';

let raw = '';
for await (const chunk of process.stdin) raw += chunk;
let input = {};
try { input = JSON.parse(raw || '{}'); } catch {}

const event = input.hook_event_name || process.argv[2] || 'Stop';
const project = path.basename(input.cwd || process.cwd()) || 'Claude';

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
  title = `Claude braucht dich · ${project}`;
  body = oneLine(msg || 'Rückfrage', 200);
  kind = 'ask';
} else {
  if (input.stop_hook_active) process.exit(0);
  title = `Claude ist fertig · ${project}`;
  body = oneLine(lastAssistantText() || 'Antwort ist da.', 180);
  kind = 'done';
}

const script = path.join(path.dirname(new URL(import.meta.url).pathname).replace(/^\/([A-Za-z]:)/, '$1'), 'toast.ps1');
const child = spawn('powershell.exe', ['-NoProfile', '-NonInteractive', '-ExecutionPolicy', 'Bypass', '-WindowStyle', 'Hidden',
  '-File', script, '-Title', title, '-Body', body, '-Kind', kind], { detached: true, stdio: 'ignore', windowsHide: true });
child.unref();
