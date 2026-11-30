<#
  animals: control the ASCII animal background in Windows Terminal.

    animals                 status
    animals on | off        show / hide them (off = no shader at all, zero cost)
    animals rotate          a different animal every 15 minutes (default)
    animals koi             stay on one: butterfly koi jellyfish dragonfly frog crane crab
    animals next            switch to the next one now
    animals gamemode on|off pause automatically while a game / fullscreen app is in front (default on)
    animals install         set up (settings.json keys, background task, `animals` command)
    animals uninstall       remove all of it again

  How it works: Windows Terminal compiles the shader file it is pointed at. That file
  (active-a.hlsl / active-b.hlsl, alternating so WT notices the change) just picks the
  animal and includes animals-core.hlsl. A scheduled task runs `animals tick` every
  minute: it pauses the animals while a game is in front (an animated shader makes WT
  redraw at full refresh rate even when hidden) and rotates when due and you are idle.
#>
param([Parameter(Position = 0)][string]$Command = "status", [Parameter(Position = 1)][string]$Arg = "")

$ErrorActionPreference = "Stop"
$Root = $PSScriptRoot
# The background task runs hidden, so failures go to animals.log (kept small) instead of nowhere.
trap {
    $log = Join-Path $PSScriptRoot "animals.log"
    try {
        if ((Test-Path $log) -and (Get-Item $log).Length -gt 64KB) { Remove-Item $log }
        Add-Content $log ("{0:yyyy-MM-dd HH:mm:ss} [{1}] {2} (line {3})" -f (Get-Date), $Command, $_, $_.InvocationInfo.ScriptLineNumber)
    } catch { }
    Write-Error $_ -ErrorAction Continue
    exit 1
}
# Windows Terminal's settings.json: Store/winget build, Preview, or unpackaged (scoop / portable).
# Set TERMINAL_ANIMALS_SETTINGS to point somewhere else.
$Settings = $env:TERMINAL_ANIMALS_SETTINGS
if (-not $Settings) {
    $Settings = @(
        "Packages\Microsoft.WindowsTerminal_8wekyb3d8bbwe\LocalState\settings.json",
        "Packages\Microsoft.WindowsTerminalPreview_8wekyb3d8bbwe\LocalState\settings.json",
        "Microsoft\Windows Terminal\settings.json"
    ) | ForEach-Object { Join-Path $env:LOCALAPPDATA $_ } | Where-Object { Test-Path $_ } | Select-Object -First 1
}
if (-not $Settings -or -not (Test-Path $Settings)) { throw "Windows Terminal settings.json not found (start Windows Terminal once, then try again)" }
$StateFile = Join-Path $Root "state.json"
$TaskName = "TerminalAnimalsRotate"
$Docs = [Environment]::GetFolderPath("MyDocuments")
$ShellProfiles = @(
    (Join-Path $Docs "WindowsPowerShell\Microsoft.PowerShell_profile.ps1"),  # Windows PowerShell 5.1
    (Join-Path $Docs "PowerShell\Microsoft.PowerShell_profile.ps1")          # PowerShell 7
)
$Names = @("butterfly", "koi", "jellyfish", "dragonfly", "frog", "crane", "crab")
$RotateMinutes = 15
$KeyShader = "experimental.pixelShaderPath"
$KeyImage = "experimental.pixelShaderImagePath"

function Get-State {
    $s = $null
    if (Test-Path $StateFile) { try { $s = Get-Content $StateFile -Raw | ConvertFrom-Json } catch { } }
    if (-not $s) { $s = [pscustomobject]@{ enabled = $true; mode = "rotate"; animal = 1; lastSwitch = 0; slot = "a" } }
    foreach ($k in @{ autoPaused = $false; gameMode = $true }.GetEnumerator()) {
        if (-not ($s.PSObject.Properties.Name -contains $k.Key)) { $s | Add-Member -NotePropertyName $k.Key -NotePropertyValue $k.Value }
    }
    return $s
}
function Save-State($s) { $s | ConvertTo-Json | Set-Content $StateFile -Encoding UTF8 }

function Escape-Json([string]$v) { return $v.Replace('\', '\\') }

# Set one string value inside profiles.defaults, inserting the key if it is missing.
# Text-level edit, so the rest of settings.json keeps its formatting.
function Set-DefaultsValue([string]$raw, [string]$key, [string]$value) {
    $k = [regex]::Escape($key)
    $v = Escape-Json $value
    # the value may be a string or null (WT rewrites "" as null when it saves settings.json)
    $pattern = '("' + $k + '"\s*:\s*)(?:"(?:[^"\\]|\\.)*"|null)'
    $m = [regex]::Match($raw, '"defaults"\s*:\s*\{')
    if (-not $m.Success) { throw "profiles.defaults not found in settings.json" }
    # only look inside the defaults object
    $depth = 0; $end = -1
    for ($i = $m.Index + $m.Length - 1; $i -lt $raw.Length; $i++) {
        $ch = $raw[$i]
        if ($ch -eq '{') { $depth++ } elseif ($ch -eq '}') { $depth--; if ($depth -eq 0) { $end = $i; break } }
    }
    $body = $raw.Substring($m.Index, $end - $m.Index + 1)
    if ([regex]::IsMatch($body, $pattern)) {
        $body = [regex]::Replace($body, $pattern, { param($x) $x.Groups[1].Value + '"' + $v + '"' })
    } else {
        $inner = $body.Substring($body.IndexOf('{') + 1, $body.Length - $body.IndexOf('{') - 2)
        $line = "`"$key`": `"$v`""
        if ($inner.Trim().Length -eq 0) {
            $body = '"defaults": ' + "`r`n        {`r`n            $line`r`n        }"
        } else {
            $body = $body.Substring(0, $body.IndexOf('{') + 1) + "`r`n            $line," + $inner + '}'
        }
    }
    return $raw.Substring(0, $m.Index) + $body + $raw.Substring($end + 1)
}

function Write-Settings([string]$shader) {
    $raw = Get-Content $Settings -Raw -Encoding UTF8
    $new = Set-DefaultsValue $raw $KeyShader $shader
    $new = Set-DefaultsValue $new $KeyImage (Join-Path $Root "glyphs.png")
    # never write a settings.json that does not parse
    try { $null = $new | ConvertFrom-Json } catch { throw "refusing to write settings.json: result would not be valid JSON ($_)" }
    if ($new -ne $raw) { [IO.File]::WriteAllText($Settings, $new, (New-Object Text.UTF8Encoding $false)) }
}

# Seconds on the shader's clock: WT uses QueryPerformanceCounter modulo 1000 s.
function Get-ShaderTime {
    $ts = [Diagnostics.Stopwatch]::GetTimestamp()
    $f = [Diagnostics.Stopwatch]::Frequency
    return ($ts % ($f * 1000)) / $f
}

function Apply($s) {
    if (-not $s.enabled -or $s.autoPaused) { Write-Settings ""; return }
    $s.slot = if ($s.slot -eq "a") { "b" } else { "a" }
    $file = Join-Path $Root "active-$($s.slot).hlsl"
    $born = [math]::Round(((Get-ShaderTime) + 0.6) % 1000, 2)
    $text = "// written by animals.ps1: $($Names[$s.animal])`r`n#define ANIMAL $($s.animal)`r`n#define BORN $($born.ToString([Globalization.CultureInfo]::InvariantCulture))`r`n#include `"animals-core.hlsl`"`r`n"
    [IO.File]::WriteAllText($file, $text)
    Write-Settings $file
    $s.lastSwitch = [DateTimeOffset]::UtcNow.ToUnixTimeSeconds()
}

# Idle time + "is a game / fullscreen app in front?" from a tiny precompiled helper
# (compiled once by `install`, so the minutely tick never starts the C# compiler).
$HelperDll = Join-Path $Root "TaHelper.dll"
$HelperSrc = @'
using System; using System.Runtime.InteropServices; using System.Diagnostics;
public static class TaHelper {
  [StructLayout(LayoutKind.Sequential)] struct LII { public uint cbSize; public uint dwTime; }
  [DllImport("user32.dll")] static extern bool GetLastInputInfo(ref LII p);
  [DllImport("shell32.dll")] static extern int SHQueryUserNotificationState(out int s);
  [DllImport("user32.dll")] static extern IntPtr GetForegroundWindow();
  [DllImport("user32.dll")] static extern uint GetWindowThreadProcessId(IntPtr h, out uint pid);
  public static double IdleSeconds() { var l = new LII(); l.cbSize = (uint)Marshal.SizeOf(l); GetLastInputInfo(ref l); return ((uint)Environment.TickCount - l.dwTime) / 1000.0; }
  // 2 = busy (fullscreen / borderless app), 3 = D3D exclusive fullscreen, 4 = presentation mode
  public static int NotificationState() { int s; return SHQueryUserNotificationState(out s) == 0 ? s : 0; }
  public static string ForegroundProcess() {
    uint pid; GetWindowThreadProcessId(GetForegroundWindow(), out pid);
    try { return Process.GetProcessById((int)pid).ProcessName; } catch { return ""; }
  }
  [DllImport("user32.dll")] static extern IntPtr MonitorFromWindow(IntPtr h, uint flags);
  [DllImport("user32.dll")] static extern bool IsIconic(IntPtr h);
  [DllImport("user32.dll")] static extern bool IsWindowVisible(IntPtr h);
  [DllImport("user32.dll", CharSet = CharSet.Unicode)] static extern IntPtr FindWindowEx(IntPtr p, IntPtr a, string c, string n);
  // Is a (non-minimised) Windows Terminal window showing on a different monitor than the app in front?
  public static bool TerminalBesideForeground() {
    IntPtr fgMon = MonitorFromWindow(GetForegroundWindow(), 2);
    IntPtr h = IntPtr.Zero;
    while ((h = FindWindowEx(IntPtr.Zero, h, "CASCADIA_HOSTING_WINDOW_CLASS", null)) != IntPtr.Zero) {
      if (IsWindowVisible(h) && !IsIconic(h) && MonitorFromWindow(h, 2) != fgMon) return true;
    }
    return false;
  }
}
'@
function Use-Helper {
    if (-not ("TaHelper" -as [type])) {
        if (Test-Path $HelperDll) { Add-Type -Path $HelperDll } else { Add-Type -TypeDefinition $HelperSrc }
    }
}
function Get-IdleSeconds { Use-Helper; return [TaHelper]::IdleSeconds() }
function Test-GameInFront {
    Use-Helper
    $q = [TaHelper]::NotificationState()
    if ($q -lt 2 -or $q -gt 4) { return $false }
    if ([TaHelper]::ForegroundProcess() -eq "WindowsTerminal") { return $false }
    # a terminal on the other monitor is still in view: keep the animals there
    return -not [TaHelper]::TerminalBesideForeground()
}

function Show-Status($s) {
    $mode = if (-not $s.enabled) { "off" } elseif ($s.mode -eq "rotate") { "rotating every $RotateMinutes min" } else { "fixed" }
    $task = Get-ScheduledTask -TaskName $TaskName -ErrorAction SilentlyContinue
    "animals: $mode, now showing $($Names[$s.animal])$(if ($s.autoPaused) { ' (paused: game / fullscreen app in front)' })"
    "  game mode (auto-pause for games & fullscreen apps): $(if ($s.gameMode) { 'on' } else { 'off' })"
    "  background task: $(if ($task) { $task.State } else { 'not installed' })"
    "  commands: on | off | rotate | next | gamemode on|off | $($Names -join ' | ')"
}

$s = Get-State
$cmd = $Command.ToLowerInvariant()
switch ($cmd) {
    "status" { Show-Status $s; break }
    "on" { $s.enabled = $true; $s.autoPaused = $false; Apply $s; Save-State $s; Show-Status $s; break }
    "off" { $s.enabled = $false; $s.autoPaused = $false; Apply $s; Save-State $s; "animals: off (no shader, no cost). 'animals on' brings them back."; break }
    "gamemode" {
        $s.gameMode = $Arg -ne "off"
        if (-not $s.gameMode -and $s.autoPaused) { $s.autoPaused = $false; Apply $s }
        Save-State $s; Show-Status $s; break
    }
    "rotate" { $s.enabled = $true; $s.mode = "rotate"; Apply $s; Save-State $s; Show-Status $s; break }
    "next" { $s.enabled = $true; $s.animal = ($s.animal + 1) % $Names.Count; Apply $s; Save-State $s; Show-Status $s; break }
    "tick" {
        # from the scheduled task (every minute)
        if (-not $s.enabled) { break }
        # game mode: an animated shader makes WT redraw at full refresh rate even when hidden,
        # so step aside while a game or other fullscreen app is in front
        if ($s.gameMode) {
            $game = Test-GameInFront
            if ($game -and -not $s.autoPaused) { $s.autoPaused = $true; Apply $s; Save-State $s; break }
            if (-not $game -and $s.autoPaused) { $s.autoPaused = $false; Apply $s; Save-State $s; break }
        }
        if ($s.autoPaused) { break }
        # rotation: when due, but never while you are typing
        if ($s.mode -ne "rotate") { break }
        $age = [DateTimeOffset]::UtcNow.ToUnixTimeSeconds() - $s.lastSwitch
        if ($age -lt $RotateMinutes * 60 - 30) { break }
        if ((Get-IdleSeconds) -lt 30) { break }
        $s.animal = ($s.animal + 1) % $Names.Count
        Apply $s; Save-State $s
        break
    }
    "install" {
        # Always set up from Windows PowerShell 5.1: the helper DLL it compiles loads in both
        # 5.1 (used by the background task) and PowerShell 7, the other way round does not.
        # (without PowerShell 7's module path, which Windows PowerShell cannot load its modules from)
        if ($PSVersionTable.PSEdition -eq "Core") {
            $old = $env:PSModulePath; $env:PSModulePath = $null
            try { & powershell.exe -NoProfile -ExecutionPolicy Bypass -File $PSCommandPath install } finally { $env:PSModulePath = $old }
            break
        }
        [void][IO.Directory]::CreateDirectory((Join-Path $Root "backups"))
        $bak = Join-Path $Root ("backups\wt-settings-" + (Get-Date -Format "yyyyMMdd-HHmmss") + "-animals.json")
        Copy-Item $Settings $bak
        $s.enabled = $true; $s.autoPaused = $false; Apply $s; Save-State $s
        # helper DLL for the tick (idle time, fullscreen detection)
        if (Test-Path $HelperDll) { Remove-Item $HelperDll -ErrorAction SilentlyContinue }
        if (-not (Test-Path $HelperDll)) { Add-Type -TypeDefinition $HelperSrc -OutputAssembly $HelperDll -OutputType Library }
        # background task: every minute, hidden (wscript runs tick.vbs without a window)
        $action = New-ScheduledTaskAction -Execute "wscript.exe" -Argument "`"$(Join-Path $Root 'tick.vbs')`""
        $trigger = New-ScheduledTaskTrigger -Once -At (Get-Date).AddMinutes(1) -RepetitionInterval (New-TimeSpan -Minutes 1)
        $opts = New-ScheduledTaskSettingsSet -AllowStartIfOnBatteries -DontStopIfGoingOnBatteries -ExecutionTimeLimit (New-TimeSpan -Minutes 2) -MultipleInstances IgnoreNew -Priority 9
        Register-ScheduledTask -TaskName $TaskName -Action $action -Trigger $trigger -Settings $opts -Description "Rotates the ASCII animals in Windows Terminal ($Root)" -Force | Out-Null
        # `animals` command + prompt in both Windows PowerShell 5.1 and PowerShell 7
        $line = ". `"$(Join-Path $Root 'profile-snippet.ps1')`""
        foreach ($pf in $ShellProfiles) {
            if (-not (Test-Path $pf)) { New-Item -ItemType File -Path $pf -Force | Out-Null }
            if (-not (Select-String -Path $pf -SimpleMatch $line -Quiet)) { Add-Content -Path $pf -Value $line }
        }
        "installed. settings.json backup: $bak"
        Show-Status $s
        break
    }
    "uninstall" {
        Unregister-ScheduledTask -TaskName $TaskName -Confirm:$false -ErrorAction SilentlyContinue
        $raw = Get-Content $Settings -Raw -Encoding UTF8
        foreach ($k in @($KeyShader, $KeyImage)) {
            $raw = [regex]::Replace($raw, '\s*"' + [regex]::Escape($k) + '"\s*:\s*(?:"(?:[^"\\]|\\.)*"|null)\s*,?', '')
        }
        $raw = [regex]::Replace($raw, ',(\s*\})', '$1')
        try { $null = $raw | ConvertFrom-Json } catch { throw "refusing to write settings.json: result would not be valid JSON ($_)" }
        [IO.File]::WriteAllText($Settings, $raw, (New-Object Text.UTF8Encoding $false))
        $snippet = Join-Path $Root 'profile-snippet.ps1'
        foreach ($pf in $ShellProfiles) {
            if (Test-Path $pf) {
                $lines = @(Get-Content $pf)
                $keep = @($lines | Where-Object { -not $_.Contains($snippet) })
                if ($keep.Count -ne $lines.Count) { Set-Content -Path $pf -Value $keep }
            }
        }
        "uninstalled (files in $Root are left in place)."
        break
    }
    default {
        $i = [array]::IndexOf($Names, $cmd)
        if ($i -lt 0 -and $cmd -eq "jelly") { $i = 2 }
        if ($i -lt 0) { "unknown: $Command"; Show-Status $s; break }
        $s.enabled = $true; $s.mode = "fixed"; $s.animal = $i
        Apply $s; Save-State $s; Show-Status $s
    }
}
