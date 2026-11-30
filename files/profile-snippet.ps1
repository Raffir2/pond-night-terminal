# Pond Night terminal setup: `animals` command, prompt, colours, tools.
# Your PowerShell profile dot-sources this file (the installer adds that one line).
# ([IO.File]::Exists instead of Test-Path throughout: the first Test-Path of a session costs 20-40 ms)
$global:TARoot = $PSScriptRoot
function global:animals {
    param([Parameter(Position = 0)][string]$Command, [Parameter(Position = 1)][string]$Name, [Parameter(ValueFromRemainingArguments = $true)][string[]]$Value)
    $a = @(); if ($Command) { $a += $Command; if ($Name) { $a += $Name; if ($Value) { $a += $Value } } }
    & (Join-Path $global:TARoot "animals.ps1") @a
}

# Only for interactive terminals; skipped inside Claude Code's tool shells.
if (-not $env:CLAUDECODE -and [Environment]::UserInteractive -and $Host.Name -eq 'ConsoleHost') {
    . (Join-Path $global:TARoot "prompt.ps1")
    $env:STARSHIP_LOG = "error"   # no "scan timed out" warnings in the terminal
    # your prompt variant is rebuilt when the shipped starship.toml is newer (after an update or an edit)
    if ([IO.File]::Exists($global:TP.UserToml) -and [IO.File]::GetLastWriteTimeUtc($global:TP.UserToml) -lt [IO.File]::GetLastWriteTimeUtc($global:TP.Toml)) {
        try { $null = animals prompt-refresh } catch { }
    }
    $env:STARSHIP_CONFIG = if ([IO.File]::Exists($global:TP.UserToml)) { $global:TP.UserToml } else { $global:TP.Toml }

    $starship = Join-Path $env:USERPROFILE "scoop\apps\starship\current\starship.exe"
    if ([IO.File]::Exists($starship)) {
        # Starship's init normally starts starship.exe twice per new tab. Its output only changes
        # when starship is updated, so keep it in a file (UTF-8 with BOM, so Windows PowerShell 5.1
        # reads the prompt symbols right) and rebuild it when starship.exe is newer.
        $init = Join-Path $env:LOCALAPPDATA "terminal-animals\starship-init.ps1"
        if (-not [IO.File]::Exists($init) -or [IO.File]::GetLastWriteTimeUtc($init) -lt [IO.File]::GetLastWriteTimeUtc($starship)) {
            [void][IO.Directory]::CreateDirectory((Split-Path $init))
            $tmp = "$init.tmp"
            $p = Start-Process -FilePath $starship -ArgumentList "init", "powershell", "--print-full-init" -NoNewWindow -Wait -PassThru -RedirectStandardOutput $tmp
            if ($p.ExitCode -eq 0) {
                $text = [IO.File]::ReadAllText($tmp, [Text.Encoding]::UTF8)
                # the init also starts starship once more just for the (constant) continuation
                # prompt; bake that string in instead (another ~70 ms per tab)
                $p2 = Start-Process -FilePath $starship -ArgumentList "prompt", "--continuation" -NoNewWindow -Wait -PassThru -RedirectStandardOutput $tmp
                if ($p2.ExitCode -eq 0) {
                    $cont = [IO.File]::ReadAllText($tmp, [Text.Encoding]::UTF8).Replace("'", "''")
                    $text = [regex]::Replace($text, "(?s)Set-PSReadLineOption -ContinuationPrompt \(\s*Invoke-Native[^)]*\)\s*\)",
                        { param($m) "Set-PSReadLineOption -ContinuationPrompt '$cont'" })
                }
                [IO.File]::WriteAllText($init, $text, (New-Object Text.UTF8Encoding $true))
            }
            Remove-Item $tmp -ErrorAction SilentlyContinue
        }
        if ([IO.File]::Exists($init)) { . $init } else { Invoke-Expression (& $starship init powershell) }
    } elseif (Get-Command starship -ErrorAction SilentlyContinue) {
        # starship from somewhere else (winget, cargo...): plain init, no cache
        Invoke-Expression (& starship init powershell)
    }
    . (Join-Path $global:TARoot "tools.ps1")

    # Tab completes `animals <command>` and `animals set <name> <value>`
    $global:TAWords = @{
        animals  = "butterfly", "koi", "jellyfish", "dragonfly", "frog", "crane", "crab"
        commands = "on", "off", "rotate", "next", "config", "set", "reset", "preset", "snooze", "doctor", "update", "version", "help"
        settings = "intensity", "density", "speed", "text-halo", "motion", "rotation", "rotation-order", "rotate-minutes", "gamemode", "pause-hidden", "pause-battery", "pause-idle",
            "prompt-git", "prompt-time", "usage-prompt", "warn", "hot", "statusline", "notify", "notify-sound", "notify-usage", "language"
        presets  = "calm", "lively", "faint", "saver"
        values   = @{
            "motion" = "smooth", "eco", "still"; "rotation-order" = "sequence", "random"; "prompt-git" = "full", "branch", "off"
            "notify" = "all", "ask", "off"; "language" = "auto", "de", "en"
            "rotation" = "all", "butterfly", "koi", "jellyfish", "dragonfly", "frog", "crane", "crab"
            "statusline" = "account", "model", "context", "5h", "week", "folder"
            "intensity" = "0.3", "0.45", "0.62", "0.8"; "density" = "0.4", "0.7", "1", "1.5"; "speed" = "0.5", "1", "1.5"; "text-halo" = "0", "0.5", "0.9", "1"
            "rotate-minutes" = "5", "15", "30", "60"; "pause-idle" = "0", "5", "10", "30"; "warn" = "50", "60", "70"; "hot" = "80", "85", "90"
        }
    }
    Register-ArgumentCompleter -CommandName animals -ParameterName Command -ScriptBlock {
        param($c, $p, $word) ($global:TAWords.commands + $global:TAWords.animals) -like "$word*"
    }
    Register-ArgumentCompleter -CommandName animals -ParameterName Name -ScriptBlock {
        param($c, $p, $word, $ast, $bound)
        $list = switch ($bound.Command) { "set" { $global:TAWords.settings } "reset" { $global:TAWords.settings } "preset" { $global:TAWords.presets } "snooze" { "15", "30", "60", "off" } default { @() } }
        $list -like "$word*"
    }
    Register-ArgumentCompleter -CommandName animals -ParameterName Value -ScriptBlock {
        param($c, $p, $word, $ast, $bound)
        if ($bound.Command -ne "set") { return }
        $list = if ($global:TAWords.values.ContainsKey("$($bound.Name)")) { $global:TAWords.values["$($bound.Name)"] } else { "on", "off" }
        $list -like "$word*"
    }
}
