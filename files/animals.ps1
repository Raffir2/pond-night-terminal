<#
  animals: control the ASCII animal background in Windows Terminal and the settings of this setup.

    animals                 status
    animals on | off        show / hide them (off = no shader, no background task: zero cost)
    animals rotate          a different animal every 15 minutes (default)
    animals koi             stay on one: butterfly koi jellyfish dragonfly frog crane crab
    animals next            switch to the next one now
    animals config          list all settings with their values
    animals set <name> <value>     change a setting, e.g.  animals set intensity 0.4
    animals reset [<name>]  one setting (or all) back to default
    animals install         set up (settings.json keys, background task, `animals` command)
    animals uninstall       remove all of it again

  How it works: Windows Terminal compiles the shader file it is pointed at. That file
  (active-a.hlsl / active-b.hlsl, alternating so WT notices the change) just picks the
  animal, sets your preferences and includes animals-core.hlsl.
  A scheduled task starts TaTick.exe every minute, a tiny program built at install time from
  the C# source below. It checks in a few milliseconds whether anything is to do (pause for a
  game, a hidden window, battery; rotate when due and you are idle) and only then starts
  `animals tick` here. An animated shader makes WT redraw at full refresh rate even when
  hidden, which is why the pauses exist.
#>
param(
    [Parameter(Position = 0)][string]$Command = "status",
    [Parameter(Position = 1)][string]$Arg = "",
    [Parameter(Position = 2, ValueFromRemainingArguments = $true)][string[]]$Rest = @()
)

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
$ConfigFile = Join-Path $Root "config.json"
# (TERMINAL_ANIMALS_TASK: another task name, for a second install or for testing)
$TaskName = if ($env:TERMINAL_ANIMALS_TASK) { $env:TERMINAL_ANIMALS_TASK } else { "TerminalAnimalsRotate" }
$Docs = [Environment]::GetFolderPath("MyDocuments")
$ShellProfiles = @(
    (Join-Path $Docs "WindowsPowerShell\Microsoft.PowerShell_profile.ps1"),  # Windows PowerShell 5.1
    (Join-Path $Docs "PowerShell\Microsoft.PowerShell_profile.ps1")          # PowerShell 7
)
$Names = @("butterfly", "koi", "jellyfish", "dragonfly", "frog", "crane", "crab")
$KeyShader = "experimental.pixelShaderPath"
$KeyImage = "experimental.pixelShaderImagePath"
$Inv = [Globalization.CultureInfo]::InvariantCulture

# -- settings ----------------------------------------------------------------------------
# name on the command line -> key in config.json, type, default. config.json only holds what
# differs from the defaults; prompt.ps1, statusline.mjs, notify.mjs and TaTick.exe read it too.
$Defs = [ordered]@{
    "intensity"      = @{ key = "intensity";     type = "num";  def = 0.62; min = 0;   max = 1;    shader = $true; help = "how strongly the animals show through (0-1)" }
    "density"        = @{ key = "density";       type = "num";  def = 0.7;  min = 0.1; max = 3;    shader = $true; help = "how many animals (1 = as in the original)" }
    "speed"          = @{ key = "speed";         type = "num";  def = 1.0;  min = 0.1; max = 3;    shader = $true; help = "how fast they move" }
    "text-halo"      = @{ key = "textHalo";      type = "num";  def = 0.9;  min = 0;   max = 1;    shader = $true; help = "how much they fade next to text (0-1)" }
    "rotation"       = @{ key = "rotation";      type = "list"; def = $Names; of = $Names;         help = "animals that take part in the rotation (or: all)" }
    "rotate-minutes" = @{ key = "rotateMinutes"; type = "num";  def = 15;   min = 1;   max = 1440; help = "minutes between two animals" }
    "gamemode"       = @{ key = "gamemode";      type = "bool"; def = $true;                       help = "pause while a game / fullscreen app is in front" }
    "pause-hidden"   = @{ key = "pauseHidden";   type = "bool"; def = $true;                       help = "pause while every terminal window is minimised" }
    "pause-battery"  = @{ key = "pauseBattery";  type = "bool"; def = $true;                       help = "pause while the PC runs on battery" }
    "pause-idle"     = @{ key = "pauseIdle";     type = "num";  def = 0;    min = 0;   max = 1440; help = "pause after this many minutes without input (0 = never)" }
    "usage-prompt"   = @{ key = "usagePrompt";   type = "bool"; def = $true;                       help = "show Claude usage in the prompt" }
    "warn"           = @{ key = "warn";          type = "num";  def = 60;   min = 1;   max = 100;  help = "usage percent from which numbers turn yellow" }
    "hot"            = @{ key = "hot";           type = "num";  def = 85;   min = 1;   max = 100;  help = "usage percent from which numbers turn red" }
    "statusline"     = @{ key = "statusline";    type = "list"; def = @("account", "model", "context", "5h", "week", "folder"); of = @("account", "model", "context", "5h", "week", "folder"); help = "parts of the Claude Code status line, in this order" }
    "notify"         = @{ key = "notify";        type = "enum"; def = "all"; of = @("all", "ask", "off"); help = "notifications: all = done + questions, ask = questions only, off" }
    "notify-sound"   = @{ key = "notifySound";   type = "bool"; def = $true;                       help = "play a sound with notifications" }
    "language"       = @{ key = "language";      type = "enum"; def = "auto"; of = @("auto", "de", "en"); help = "language of notifications (auto = like Windows)" }
}

function Get-Config {
    $saved = $null
    if (Test-Path $ConfigFile) { try { $saved = Get-Content $ConfigFile -Raw | ConvertFrom-Json } catch { } }
    $c = @{}
    foreach ($n in $Defs.Keys) {
        $d = $Defs[$n]; $v = $d.def
        if ($saved -and $saved.PSObject.Properties[$d.key] -and $null -ne $saved.($d.key)) {
            # a hand-edited file may hold anything: keep what fits, fall back to the default otherwise
            $raw = $saved.($d.key)
            try {
                switch ($d.type) {
                    "num" { $x = [double]$raw; if ($x -ge $d.min -and $x -le $d.max) { $v = $x } }
                    "bool" { if ($raw -is [bool]) { $v = $raw } }
                    "enum" { if ($d.of -contains "$raw") { $v = "$raw" } }
                    "list" { $items = @(@($raw) | ForEach-Object { "$_" } | Where-Object { $d.of -contains $_ } | Select-Object -Unique); if ($items.Count) { $v = $items } }
                }
            } catch { }
        }
        $c[$n] = $v
    }
    return $c
}
function Test-Default([string]$n, $v) {
    $d = $Defs[$n]
    if ($d.type -eq "list") { return (@($v) -join ",") -eq (@($d.def) -join ",") }
    if ($d.type -eq "num") { return [double]$v -eq [double]$d.def }
    return $v -eq $d.def
}
function Save-Config($c) {
    $o = [ordered]@{}
    foreach ($n in $Defs.Keys) { if (-not (Test-Default $n $c[$n])) { $o[$Defs[$n].key] = $c[$n] } }
    if ($o.Count -eq 0) { Remove-Item $ConfigFile -ErrorAction SilentlyContinue; return }
    [IO.File]::WriteAllText($ConfigFile, (ConvertTo-Json -InputObject ([pscustomobject]$o) -Depth 4), (New-Object Text.UTF8Encoding $false))
}
function Format-Setting([string]$n, $v) {
    switch ($Defs[$n].type) {
        "bool" { if ($v) { "on" } else { "off" } }
        "num" { ([double]$v).ToString("0.###", $Inv) }
        "list" { if ($n -eq "rotation" -and (Test-Default $n $v)) { "all" } else { @($v) -join "," } }
        default { "$v" }
    }
}
# text from the command line -> value; throws a message for the user when it does not fit
function Convert-Setting([string]$n, [string]$text) {
    $d = $Defs[$n]; $t = $text.Trim().ToLowerInvariant()
    switch ($d.type) {
        "bool" {
            if ($t -match '^(on|true|1|yes|ja|an)$') { return $true }
            if ($t -match '^(off|false|0|no|nein|aus)$') { return $false }
            throw "${n}: on or off"
        }
        "num" {
            $x = 0.0
            if (-not [double]::TryParse($t.Replace(",", "."), [Globalization.NumberStyles]::Float, $Inv, [ref]$x)) { throw "${n}: a number from $($d.min) to $($d.max)" }
            if ($x -lt $d.min -or $x -gt $d.max) { throw "${n}: a number from $($d.min) to $($d.max)" }
            return $x
        }
        "enum" { if ($d.of -notcontains $t) { throw "${n}: one of $($d.of -join ', ')" }; return $t }
        "list" {
            if ($t -eq "all" -or $t -eq "") { return @($d.def) }
            $items = @($t -split '[,;\s]+' | Where-Object { $_ } | Select-Object -Unique)
            $bad = @($items | Where-Object { $d.of -notcontains $_ })
            if ($bad.Count) { throw "${n}: unknown '$($bad -join ', ')' - choose from $($d.of -join ', ')" }
            return $items
        }
    }
}
function Show-Config($c) {
    "settings (animals set <name> <value>, animals reset <name>):"
    foreach ($n in $Defs.Keys) {
        $mark = if (Test-Default $n $c[$n]) { " " } else { "*" }
        "  {0} {1,-15} {2,-38} {3}" -f $mark, $n, (Format-Setting $n $c[$n]), $Defs[$n].help
    }
    "  (* = changed by you; stored in $ConfigFile)"
}

# -- state -------------------------------------------------------------------------------
function Get-State {
    $s = $null
    if (Test-Path $StateFile) { try { $s = Get-Content $StateFile -Raw | ConvertFrom-Json } catch { } }
    if (-not $s) { $s = [pscustomobject]@{ enabled = $true; mode = "rotate"; animal = 1; lastSwitch = 0; slot = "a" } }
    foreach ($k in @{ autoPaused = $false; pauseReason = "" }.GetEnumerator()) {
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

function Apply($s, $c) {
    if (-not $s.enabled -or $s.autoPaused) { Write-Settings ""; return }
    $s.slot = if ($s.slot -eq "a") { "b" } else { "a" }
    $file = Join-Path $Root "active-$($s.slot).hlsl"
    $born = [math]::Round(((Get-ShaderTime) + 0.6) % 1000, 2)
    $f = { param($x) ([double]$x).ToString("0.0###", $Inv) }
    $text = @(
        "// written by animals.ps1: $($Names[$s.animal])"
        "#define ANIMAL $($s.animal)"
        "#define BORN $(& $f $born)"
        "#define INTENSITY $(& $f $c['intensity'])"
        "#define DENSITY $(& $f $c['density'])"
        "#define SPEED $(& $f $c['speed'])"
        "#define TEXT_HALO $(& $f $c['text-halo'])"
        '#include "animals-core.hlsl"'
    ) -join "`r`n"
    [IO.File]::WriteAllText($file, $text + "`r`n")
    Write-Settings $file
    $s.lastSwitch = [DateTimeOffset]::UtcNow.ToUnixTimeSeconds()
}

# -- helper (C#) -------------------------------------------------------------------------
# Compiled once by `install` into TaHelper.dll (used from PowerShell) and TaTick.exe (started by
# the scheduled task every minute; exits after a few milliseconds when nothing is to do).
$HelperDll = Join-Path $Root "TaHelper.dll"
$TickExe = Join-Path $Root "TaTick.exe"
$HelperSrc = @'
using System; using System.IO; using System.Threading; using System.Diagnostics; using System.Globalization;
using System.Runtime.InteropServices;

public static class TaHelper {
  [StructLayout(LayoutKind.Sequential)] struct LII { public uint cbSize; public uint dwTime; }
  [StructLayout(LayoutKind.Sequential)] struct SPS { public byte ACLineStatus, BatteryFlag, BatteryLifePercent, SystemStatusFlag; public int BatteryLifeTime, BatteryFullLifeTime; }
  [DllImport("user32.dll")] static extern bool GetLastInputInfo(ref LII p);
  [DllImport("shell32.dll")] static extern int SHQueryUserNotificationState(out int s);
  [DllImport("user32.dll")] static extern IntPtr GetForegroundWindow();
  [DllImport("user32.dll")] static extern uint GetWindowThreadProcessId(IntPtr h, out uint pid);
  [DllImport("user32.dll")] static extern IntPtr MonitorFromWindow(IntPtr h, uint flags);
  [DllImport("user32.dll")] static extern bool IsIconic(IntPtr h);
  [DllImport("user32.dll")] static extern bool IsWindowVisible(IntPtr h);
  [DllImport("user32.dll", CharSet = CharSet.Unicode)] static extern IntPtr FindWindowEx(IntPtr p, IntPtr a, string c, string n);
  [DllImport("kernel32.dll")] static extern bool GetSystemPowerStatus(out SPS s);
  const string WT = "CASCADIA_HOSTING_WINDOW_CLASS";

  public static double IdleSeconds() { var l = new LII(); l.cbSize = (uint)Marshal.SizeOf(l); GetLastInputInfo(ref l); return ((uint)Environment.TickCount - l.dwTime) / 1000.0; }
  // 2 = busy (fullscreen / borderless app), 3 = D3D exclusive fullscreen, 4 = presentation mode
  public static int NotificationState() { int s; return SHQueryUserNotificationState(out s) == 0 ? s : 0; }
  public static string ForegroundProcess() {
    uint pid; GetWindowThreadProcessId(GetForegroundWindow(), out pid);
    try { return Process.GetProcessById((int)pid).ProcessName; } catch { return ""; }
  }
  // Is a (non-minimised) Windows Terminal window showing on a different monitor than the app in front?
  public static bool TerminalBesideForeground() {
    IntPtr fgMon = MonitorFromWindow(GetForegroundWindow(), 2);
    IntPtr h = IntPtr.Zero;
    while ((h = FindWindowEx(IntPtr.Zero, h, WT, null)) != IntPtr.Zero) {
      if (IsWindowVisible(h) && !IsIconic(h) && MonitorFromWindow(h, 2) != fgMon) return true;
    }
    return false;
  }
  // 0 = no terminal window open, 1 = open but all minimised, 2 = at least one on screen
  public static int TerminalWindows() {
    int r = 0; IntPtr h = IntPtr.Zero;
    while ((h = FindWindowEx(IntPtr.Zero, h, WT, null)) != IntPtr.Zero) {
      if (!IsWindowVisible(h)) continue;
      if (!IsIconic(h)) return 2;
      r = 1;
    }
    return r;
  }
  public static bool OnBattery() { SPS s; return GetSystemPowerStatus(out s) && s.ACLineStatus == 0; }
  public static bool GameInFront() {
    int q = NotificationState();
    if (q < 2 || q > 4) return false;
    if (ForegroundProcess() == "WindowsTerminal") return false;
    return !TerminalBesideForeground();   // a terminal on the other monitor is still in view
  }
  // Why the animals should be paused right now; "" = they should run.
  public static string PauseReason(bool gameMode, bool pauseHidden, bool pauseBattery, double pauseIdleMinutes) {
    if (pauseBattery && OnBattery()) return "battery";
    if (pauseHidden && TerminalWindows() == 1) return "hidden";
    if (gameMode && GameInFront()) return "game";
    if (pauseIdleMinutes > 0 && IdleSeconds() >= pauseIdleMinutes * 60) return "idle";
    return "";
  }
}

public static class TaTick {
  // value of "key": in a flat JSON text (string, number, true/false), null when absent.
  // Done by hand: this runs every minute, and loading the regex engine would double its cost.
  static string Raw(string json, string key) {
    int i = json.IndexOf("\"" + key + "\"", StringComparison.Ordinal);
    if (i < 0) return null;
    i = json.IndexOf(':', i + key.Length + 2);
    if (i < 0) return null;
    i++;
    while (i < json.Length && char.IsWhiteSpace(json[i])) i++;
    if (i >= json.Length) return null;
    int start = i;
    if (json[i] == '"') { int e = json.IndexOf('"', i + 1); return e < 0 ? null : json.Substring(i + 1, e - i - 1); }
    while (i < json.Length && (char.IsLetterOrDigit(json[i]) || json[i] == '.' || json[i] == '-' || json[i] == '+')) i++;
    return json.Substring(start, i - start);
  }
  static bool B(string json, string key, bool def) { string v = Raw(json, key); return v == null ? def : v == "true"; }
  static double N(string json, string key, double def) {
    string v = Raw(json, key); double d;
    return v != null && double.TryParse(v, NumberStyles.Float, CultureInfo.InvariantCulture, out d) ? d : def;
  }
  static string Read(string p) { try { return File.ReadAllText(p); } catch { return ""; } }

  public static int Main(string[] args) {
    string root = AppDomain.CurrentDomain.BaseDirectory;
    string state = Read(Path.Combine(root, "state.json")), cfg = Read(Path.Combine(root, "config.json"));
    if (state == "" || !B(state, "enabled", true)) return 0;
    bool game = B(cfg, "gamemode", true), hidden = B(cfg, "pauseHidden", true), battery = B(cfg, "pauseBattery", true);
    double idleMin = N(cfg, "pauseIdle", 0);
    string reason = TaHelper.PauseReason(game, hidden, battery, idleMin);
    bool need;
    if (B(state, "autoPaused", false)) {
      // paused: watch until the reason is gone (or the next start takes over), so the animals
      // are back within about two seconds of you returning
      DateTime end = DateTime.UtcNow.AddSeconds(52);
      while (reason != "" && DateTime.UtcNow < end) { Thread.Sleep(2000); reason = TaHelper.PauseReason(game, hidden, battery, idleMin); }
      need = reason == "";
    } else if (reason != "") {
      need = true;
    } else {
      // rotation: when due, but never while you are typing
      double age = (DateTime.UtcNow - new DateTime(1970, 1, 1)).TotalSeconds - N(state, "lastSwitch", 0);
      need = Raw(state, "mode") == "rotate" && age >= N(cfg, "rotateMinutes", 15) * 60 - 30 && TaHelper.IdleSeconds() >= 30;
    }
    if (!need) return 0;
    ProcessStartInfo psi = new ProcessStartInfo("powershell.exe",
      "-NoProfile -NonInteractive -ExecutionPolicy Bypass -File \"" + Path.Combine(root, "animals.ps1") + "\" tick");
    psi.UseShellExecute = false; psi.CreateNoWindow = true;
    Process.Start(psi);
    return 0;
  }
}
'@
function Use-Helper {
    if (-not ("TaHelper" -as [type])) {
        if (Test-Path $HelperDll) { Add-Type -Path $HelperDll } else { Add-Type -TypeDefinition $HelperSrc }
    }
}
function Get-PauseReason($c) {
    Use-Helper
    return [TaHelper]::PauseReason([bool]$c["gamemode"], [bool]$c["pause-hidden"], [bool]$c["pause-battery"], [double]$c["pause-idle"])
}

# The task is only needed while there is something to watch; otherwise it is switched off.
function Sync-Task($s, $c) {
    $task = Get-ScheduledTask -TaskName $TaskName -ErrorAction SilentlyContinue
    if (-not $task) { return }
    $need = $s.enabled -and ($s.mode -eq "rotate" -or $c["gamemode"] -or $c["pause-hidden"] -or $c["pause-battery"] -or $c["pause-idle"] -gt 0)
    if ($need -and $task.State -eq "Disabled") { $null = Enable-ScheduledTask -TaskName $TaskName }
    elseif (-not $need -and $task.State -ne "Disabled") { $null = Disable-ScheduledTask -TaskName $TaskName }
}

function Next-Animal($s, $c) {
    $idx = @(@($c["rotation"]) | ForEach-Object { [array]::IndexOf($Names, $_) })
    return $idx[([array]::IndexOf($idx, [int]$s.animal) + 1) % $idx.Count]
}

# One round of housekeeping: pause / resume, then rotate when due.
function Invoke-Tick($s, $c) {
    if (-not $s.enabled) { return }
    $reason = Get-PauseReason $c
    if ($reason -and -not $s.autoPaused) { $s.autoPaused = $true; $s.pauseReason = $reason; Apply $s $c; Save-State $s; return }
    if (-not $reason -and $s.autoPaused) { $s.autoPaused = $false; $s.pauseReason = ""; Apply $s $c; Save-State $s; return }
    if ($s.autoPaused) { return }
    # rotation: when due, but never while you are typing
    if ($s.mode -ne "rotate") { return }
    $age = [DateTimeOffset]::UtcNow.ToUnixTimeSeconds() - $s.lastSwitch
    if ($age -lt [double]$c["rotate-minutes"] * 60 - 30) { return }
    Use-Helper
    if ([TaHelper]::IdleSeconds() -lt 30) { return }
    $next = Next-Animal $s $c
    if ($next -eq [int]$s.animal) { $s.lastSwitch = [DateTimeOffset]::UtcNow.ToUnixTimeSeconds(); Save-State $s; return }
    $s.animal = $next
    Apply $s $c; Save-State $s
}

function Show-Status($s, $c) {
    $mode = if (-not $s.enabled) { "off" } elseif ($s.mode -eq "rotate") { "rotating every $(Format-Setting 'rotate-minutes' $c['rotate-minutes']) min" } else { "fixed" }
    $why = @{ game = "game / fullscreen app in front"; hidden = "terminal minimised"; battery = "on battery"; idle = "you are away" }
    $task = Get-ScheduledTask -TaskName $TaskName -ErrorAction SilentlyContinue
    "animals: $mode, now showing $($Names[$s.animal])$(if ($s.enabled -and $s.autoPaused) { " (paused: $($why["$($s.pauseReason)"]))" })"
    "  pauses: games $(Format-Setting 'gamemode' $c['gamemode']) | minimised $(Format-Setting 'pause-hidden' $c['pause-hidden']) | battery $(Format-Setting 'pause-battery' $c['pause-battery']) | idle $(if ($c['pause-idle'] -gt 0) { "$(Format-Setting 'pause-idle' $c['pause-idle']) min" } else { 'off' })"
    "  background task: $(if ($task) { $task.State } else { 'not installed' })"
    "  commands: on | off | rotate | next | config | set <name> <value> | reset [<name>]"
    "  animals:  $($Names -join ' | ')"
}

$s = Get-State
$c = Get-Config
$cmd = $Command.ToLowerInvariant()
switch ($cmd) {
    "status" { Show-Status $s $c; break }
    "on" { $s.enabled = $true; $s.autoPaused = $false; Apply $s $c; Save-State $s; Sync-Task $s $c; Show-Status $s $c; break }
    "off" { $s.enabled = $false; $s.autoPaused = $false; Apply $s $c; Save-State $s; Sync-Task $s $c; "animals: off (no shader, no background task, no cost). 'animals on' brings them back."; break }
    "rotate" { $s.enabled = $true; $s.autoPaused = $false; $s.mode = "rotate"; Apply $s $c; Save-State $s; Sync-Task $s $c; Show-Status $s $c; break }
    "next" { $s.enabled = $true; $s.autoPaused = $false; $s.animal = Next-Animal $s $c; Apply $s $c; Save-State $s; Sync-Task $s $c; Show-Status $s $c; break }
    "tick" { Invoke-Tick $s $c; break }   # from TaTick.exe / the scheduled task
    "config" { Show-Config $c; break }
    { $_ -in "set", "gamemode" } {
        # `animals gamemode on|off` is the short form of `animals set gamemode on|off`
        $name = $Arg.ToLowerInvariant(); $value = ($Rest -join ",")
        if ($cmd -eq "gamemode") { $name = "gamemode"; $value = if ($Arg) { $Arg } else { "on" } }
        if (-not $name) { Show-Config $c; break }
        if (-not $Defs.Contains($name)) { "animals: no setting '$name'."; Show-Config $c; break }
        try { $c[$name] = Convert-Setting $name $value } catch { "animals: $($_.Exception.Message)"; break }
        Save-Config $c
        "${name}: $(Format-Setting $name $c[$name])"
        if ($Defs[$name].shader -and $s.enabled -and -not $s.autoPaused) { Apply $s $c; Save-State $s }
        if ($name -in "gamemode", "pause-hidden", "pause-battery", "pause-idle", "rotation", "rotate-minutes") { Invoke-Tick $s $c; Sync-Task $s $c }
        break
    }
    "reset" {
        $name = $Arg.ToLowerInvariant()
        if ($name -and -not $Defs.Contains($name)) { "animals: no setting '$name'."; break }
        foreach ($n in @($Defs.Keys)) { if (-not $name -or $n -eq $name) { $c[$n] = $Defs[$n].def } }
        Save-Config $c
        if ($s.enabled -and -not $s.autoPaused) { Apply $s $c; Save-State $s }
        Invoke-Tick $s $c; Sync-Task $s $c
        Show-Config $c
        break
    }
    "install" {
        # Always set up from Windows PowerShell 5.1: the helper it compiles loads in both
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
        $s.enabled = $true; $s.autoPaused = $false; $s.pauseReason = ""; Apply $s $c; Save-State $s
        # helper: TaHelper.dll for PowerShell, TaTick.exe for the task (a file in use is kept as it is)
        foreach ($t in @(@{ file = $HelperDll; kind = "Library" }, @{ file = $TickExe; kind = "WindowsApplication" })) {
            if (Test-Path $t.file) { Remove-Item $t.file -ErrorAction SilentlyContinue }
            if (-not (Test-Path $t.file)) {
                try { Add-Type -TypeDefinition $HelperSrc -OutputAssembly $t.file -OutputType $t.kind }
                catch { Add-Content (Join-Path $Root "animals.log") ("{0:yyyy-MM-dd HH:mm:ss} [install] could not build {1}: {2}" -f (Get-Date), $t.file, $_) }
            }
        }
        # background task, every minute: TaTick.exe (no window, a few ms). If it could not be
        # built, the older way: wscript runs tick.vbs, which starts `animals tick` hidden.
        $action = if (Test-Path $TickExe) { New-ScheduledTaskAction -Execute $TickExe }
        else { New-ScheduledTaskAction -Execute "wscript.exe" -Argument "`"$(Join-Path $Root 'tick.vbs')`"" }
        $trigger = New-ScheduledTaskTrigger -Once -At (Get-Date).AddMinutes(1) -RepetitionInterval (New-TimeSpan -Minutes 1)
        $opts = New-ScheduledTaskSettingsSet -AllowStartIfOnBatteries -DontStopIfGoingOnBatteries -ExecutionTimeLimit (New-TimeSpan -Minutes 2) -MultipleInstances IgnoreNew -Priority 9
        Register-ScheduledTask -TaskName $TaskName -Action $action -Trigger $trigger -Settings $opts -Description "Rotates the ASCII animals in Windows Terminal ($Root)" -Force | Out-Null
        Sync-Task $s $c
        # `animals` command + prompt in both Windows PowerShell 5.1 and PowerShell 7
        $line = ". `"$(Join-Path $Root 'profile-snippet.ps1')`""
        foreach ($pf in $ShellProfiles) {
            if (-not (Test-Path $pf)) { New-Item -ItemType File -Path $pf -Force | Out-Null }
            if (-not (Select-String -Path $pf -SimpleMatch $line -Quiet)) { Add-Content -Path $pf -Value $line }
        }
        "installed. settings.json backup: $bak"
        Show-Status $s $c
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
        if ($i -lt 0) { "unknown: $Command"; Show-Status $s $c; break }
        $s.enabled = $true; $s.autoPaused = $false; $s.mode = "fixed"; $s.animal = $i
        Apply $s $c; Save-State $s; Sync-Task $s $c; Show-Status $s $c
    }
}
