# Prompt extras for Starship (dot-sourced from profile-snippet.ps1).
#
# Before every prompt this sets a few environment variables that starship.toml shows:
#   CLAUDE_*      Claude usage: 5h / weekly percent and when they reset
#   P_<ANIMAL>    the prompt arrow, in the colour of the animal swimming in the background
# Data comes from ~/.claude/usage-live.json, which the Claude Code status line
# (claude\statusline.mjs) writes while Claude Code runs. Files are re-read only when they
# change, so a prompt costs ~1 ms here. Nothing here touches the network or your login.

$global:TP = @{
    Live      = Join-Path $env:USERPROFILE ".claude\usage-live.json"
    Animals   = Join-Path $PSScriptRoot "state.json"
    Config    = Join-Path $PSScriptRoot "config.json"   # your settings (`animals config`)
    Toml      = Join-Path $PSScriptRoot "starship.toml"
    UserToml  = Join-Path $PSScriptRoot "starship.user.toml"   # written by `animals set prompt-...`
    Mtimes    = @{}
    Parsed    = @{}
}
$global:TPAnimalVars = @("P_BUTTERFLY", "P_KOI", "P_JELLY", "P_DRAGONFLY", "P_FROG", "P_CRANE", "P_CRAB")
# short weekday names in your Windows language (Mo, Di ... / Mon, Tue ...), Sunday first
$global:TPDays = [Globalization.CultureInfo]::CurrentCulture.DateTimeFormat.AbbreviatedDayNames

function global:TP-Read([string]$key) {
    $p = $global:TP[$key]
    try {
        $m = [IO.File]::GetLastWriteTimeUtc($p)
        if ($m.Year -lt 1700) { return $null }  # file missing
        if ($global:TP.Mtimes[$key] -ne $m) {
            $global:TP.Parsed[$key] = [IO.File]::ReadAllText($p) | ConvertFrom-Json
            $global:TP.Mtimes[$key] = $m
        }
        return $global:TP.Parsed[$key]
    } catch { return $null }
}

# one of your settings, or its default while you have not changed it
function global:TP-Cfg([string]$key, $default) {
    $c = TP-Read "Config"
    if ($c -and $null -ne $c.$key) { return $c.$key }
    return $default
}

function global:TP-Level($p) { if ($p -ge (TP-Cfg "hot" 85)) { "HOT" } elseif ($p -ge (TP-Cfg "warn" 60)) { "WARN" } else { "OK" } }

function global:TP-Reset($iso, [bool]$withDay) {
    if (-not $iso) { return $null }
    # PowerShell 7 hands JSON timestamps over as (UTC) DateTime objects, Windows PowerShell as text
    try {
        if ($iso -is [datetime]) { $d = $iso.ToLocalTime() }
        else { $d = ([datetimeoffset]::Parse([string]$iso, [Globalization.CultureInfo]::InvariantCulture)).LocalDateTime }
    } catch { return $null }
    $left = $d - (Get-Date)
    if ($left.TotalSeconds -le 0) { return $null }
    if ($withDay -and $left.TotalHours -gt 20) { return "$($global:TPDays[[int]$d.DayOfWeek]) $($d.ToString('HH:mm'))" }
    if ($left.TotalMinutes -lt 60) { return "$([int][math]::Ceiling($left.TotalMinutes))m" }
    return $d.ToString("HH:mm")
}

# a real null deletes the variable; plain $null would arrive as "" and, on PowerShell 7.5+,
# leave an empty variable behind that starship still prints separators for
function global:TP-Clear([string[]]$names) { foreach ($n in $names) { [Environment]::SetEnvironmentVariable($n, [NullString]::Value) } }
function global:TP-Set([string]$n, [string]$v) { [Environment]::SetEnvironmentVariable($n, $v) }

function global:TP-Usage {
    $vars = "CLAUDE_ICON", "CLAUDE_STALE", "CLAUDE_5H_OK", "CLAUDE_5H_WARN", "CLAUDE_5H_HOT", "CLAUDE_5H_RESET", "CLAUDE_WK_OK", "CLAUDE_WK_WARN", "CLAUDE_WK_HOT", "CLAUDE_WK_RESET"
    TP-Clear $vars
    if ((TP-Cfg "usagePrompt" $true) -eq $false) { return }   # animals set usage-prompt off

    # the numbers Claude Code last reported (nothing to show before its first run)
    $now = [DateTimeOffset]::UtcNow.ToUnixTimeMilliseconds()
    $live = TP-Read "Live"
    # your own extension (local.ps1, see the end of this file) may know fresher numbers
    if ($global:TP.HasLocal) {
        try { $other = TP-LocalUsage $live; if ($other -and (-not $live -or [double]$other.at -gt [double]$live.at)) { $live = $other } } catch { }
    }
    if (-not $live) { return }
    $five = $live.five; $week = $live.week
    if (-not $five -and -not $week) { return }
    $ageMin = ($now - [double]$live.at) / 60000

    # a 5h window whose reset time has passed is empty again
    $fp = $null; $fr = $null
    if ($five) {
        $fp = [int]$five.percent
        $fr = TP-Reset $five.resetsAt $false
        if (-not $fr -and $five.resetsAt) { $fp = 0 }
    }
    $wp = $null; $wr = $null
    if ($week) {
        $wp = [int]$week.percent
        $wr = TP-Reset $week.resetsAt $true
        if (-not $wr -and $week.resetsAt) { $wp = 0 }
    }

    if ($ageMin -gt 60) {
        # too old to trust the colours: show it dimmed, with its age
        $h = [int]($ageMin / 60)
        $age = if ($h -ge 24) { "$([int]($h / 24))d" } else { "${h}h" }
        $lang = TP-Cfg "language" "auto"
        $german = $lang -eq "de" -or ($lang -ne "en" -and [Globalization.CultureInfo]::CurrentUICulture.TwoLetterISOLanguageName -eq "de")
        $ago = if ($german) { "vor $age" } else { "$age ago" }
        $env:CLAUDE_STALE = "󰛄 5h $fp% · wk $wp% ($ago)"
        return
    }
    $env:CLAUDE_ICON = "󰛄"
    if ($null -ne $fp) {
        TP-Set "CLAUDE_5H_$(TP-Level $fp)" "5h $fp%"
        if ($fr) { $env:CLAUDE_5H_RESET = "󰑐 $fr" }
    }
    if ($null -ne $wp) {
        TP-Set "CLAUDE_WK_$(TP-Level $wp)" "wk $wp%"
        if ($wr) { $env:CLAUDE_WK_RESET = "󰑐 $wr" }
    }
}

function global:Invoke-Starship-PreCommand {
    try { TP-Usage } catch { }
    # prompt layout: the shipped starship.toml, or your variant of it (animals set prompt-git ...)
    $env:STARSHIP_CONFIG = if ([IO.File]::Exists($global:TP.UserToml)) { $global:TP.UserToml } else { $global:TP.Toml }
    # zoxide learns the folders you visit (hooked here, after starship has read the exit status)
    if ($global:TPZoxide) {
        $here = $ExecutionContext.SessionState.Path.CurrentFileSystemLocation.ProviderPath
        if ($here -and $here -ne $global:TPLastDir) { $global:TPLastDir = $here; zoxide add -- $here }
    }
    # prompt arrow in the current animal's colour; red after a failed command
    TP-Clear ($global:TPAnimalVars + "P_ERROR")
    $ok = $true
    $q = $origDollarQuestion   # local of starship's prompt function (dynamic scope)
    if ($q -eq $false) { $ok = $false }
    if (-not $ok) { $env:P_ERROR = [string][char]0x276F; return }
    $i = 1
    $st = TP-Read "Animals"
    if ($st -and $st.enabled) { $i = [int]$st.animal }
    TP-Set $global:TPAnimalVars[$i] ([string][char]0x276F)
}

# Syntax colours that match the Pond Night scheme (PSReadLine 2.0 takes VT sequences)
$e = [char]27
Set-PSReadLineOption -Colors @{
    Command          = "$e[38;2;125;176;255m"   # morpho blue
    Parameter        = "$e[38;2;255;138;216m"   # jellyfish pink
    Operator         = "$e[38;2;138;143;168m"
    Variable         = "$e[38;2;143;227;238m"   # water
    String           = "$e[38;2;238;182;64m"    # koi gold
    Number           = "$e[38;2;255;110;82m"    # koi red
    Type             = "$e[38;2;140;230;164m"   # frog green
    Comment          = "$e[38;2;90;96;122m"
    Keyword          = "$e[38;2;232;56;182m"
    Member           = "$e[38;2;214;217;230m"
    Default          = "$e[38;2;214;217;230m"
    ContinuationPrompt = "$e[38;2;90;96;122m"
    Emphasis         = "$e[38;2;238;182;64m"
    Selection        = "$e[48;2;42;51;80m"
}
# PowerShell 7 (PSReadLine 2.1+): grey suggestions from your history as you type; → accepts
if ((Get-Module PSReadLine).Version -ge [version]"2.1" -and -not [Console]::IsOutputRedirected) {
    try { Set-PSReadLineOption -PredictionSource History -PredictionViewStyle InlineView -Colors @{
        InlinePrediction    = "$e[38;2;90;96;122m"
        ListPrediction      = "$e[38;2;238;182;64m"
        ListPredictionSelected = "$e[48;2;42;51;80m"
    } -ErrorAction Stop } catch { }
}
Remove-Variable e

# Your own additions: a file local.ps1 next to this one is loaded here and is never touched by
# the installer or `animals update`. If it defines TP-LocalUsage (given the parsed
# usage-live.json or $null; returns the same shape: at = Unix ms, five / week = percent +
# resetsAt), the prompt shows whichever numbers are newer.
$global:TP.HasLocal = $false
$local = Join-Path $PSScriptRoot "local.ps1"
if ([IO.File]::Exists($local)) {
    try { . $local } catch { Write-Warning "local.ps1: $_" }
    $global:TP.HasLocal = [bool](Get-Command TP-LocalUsage -ErrorAction SilentlyContinue)
}
Remove-Variable local
