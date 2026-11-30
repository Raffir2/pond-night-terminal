// Shows a Windows notification without making the caller wait (used by notify.mjs and statusline.mjs).
//
// The work is done by toast.ps1. Starting PowerShell from a hook is the tricky part: started
// "detached" it has no console and does nothing, started normally it dies together with the hook,
// and through cmd.exe a terminal window flashes up. So the windowless helper TaTick.exe (built by
// `animals install`, one folder up) starts it; it needs no console and can run detached.
import fs from 'node:fs';
import path from 'node:path';
import { spawn, spawnSync } from 'node:child_process';
import { fileURLToPath } from 'node:url';

const here = path.dirname(fileURLToPath(import.meta.url));

export function showToast({ title, body, kind = 'done', sound = true, always = false }) {
  const args = ['-Title', title, '-Body', body, '-Kind', kind, '-Sound', sound ? '1' : '0', '-Always', always ? '1' : '0'];
  const helper = path.join(here, '..', 'TaTick.exe');
  try {
    if (fs.existsSync(helper)) {
      spawn(helper, ['toast', ...args], { detached: true, stdio: 'ignore', windowsHide: true }).unref();
    } else {
      // helper not built: run PowerShell directly and wait for it (about half a second)
      spawnSync('powershell.exe', ['-NoProfile', '-NonInteractive', '-ExecutionPolicy', 'Bypass', '-File', path.join(here, 'toast.ps1'), ...args],
        { stdio: 'ignore', windowsHide: true, timeout: 8000 });
    }
  } catch {}
}

// German or English: `animals set language`, otherwise like Windows
export function isGerman(cfg) {
  if (cfg.language === 'de' || cfg.language === 'en') return cfg.language === 'de';
  return (Intl.DateTimeFormat().resolvedOptions().locale || '').toLowerCase().startsWith('de');
}
