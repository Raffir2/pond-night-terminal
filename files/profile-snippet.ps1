# Pond Night terminal setup: `animals` command, prompt, colours, tools.
# Your PowerShell profile dot-sources this file (the installer adds that one line).
$global:TARoot = $PSScriptRoot
function global:animals { & (Join-Path $global:TARoot "animals.ps1") @args }

# Only for interactive terminals; skipped inside Claude Code's tool shells.
if (-not $env:CLAUDECODE -and [Environment]::UserInteractive -and $Host.Name -eq 'ConsoleHost') {
    . (Join-Path $global:TARoot "prompt.ps1")
    $env:STARSHIP_LOG = "error"   # no "scan timed out" warnings in the terminal
    $env:STARSHIP_CONFIG = Join-Path $global:TARoot "starship.toml"

    $starship = Join-Path $env:USERPROFILE "scoop\apps\starship\current\starship.exe"
    if (Test-Path $starship) {
        # Starship's init normally starts starship.exe twice per new tab. Its output only changes
        # when starship is updated, so keep it in a file (UTF-8 with BOM, so Windows PowerShell 5.1
        # reads the prompt symbols right) and rebuild it when starship.exe is newer.
        $init = Join-Path $env:LOCALAPPDATA "terminal-animals\starship-init.ps1"
        if (-not (Test-Path $init) -or [IO.File]::GetLastWriteTimeUtc($init) -lt [IO.File]::GetLastWriteTimeUtc($starship)) {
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
        if (Test-Path $init) { . $init } else { Invoke-Expression (& $starship init powershell) }
    } elseif (Get-Command starship -ErrorAction SilentlyContinue) {
        # starship from somewhere else (winget, cargo...): plain init, no cache
        Invoke-Expression (& starship init powershell)
    }
    . (Join-Path $global:TARoot "tools.ps1")
}
