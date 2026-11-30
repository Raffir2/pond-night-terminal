# CLI tools wired into PowerShell (dot-sourced from profile-snippet.ps1, after starship):
#   z <part>   jump to a folder you use (zoxide)      zi   pick one with fzf
#   Ctrl+R     fuzzy search your command history       Ctrl+T  insert file path(s)
#   Alt+C      fuzzy cd into a subfolder
#   ll / la / lt   file lists with icons + git status (eza); bat <file> = cat with colours
# Colours follow the Pond Night scheme.

# UTF-8 both ways, so icons from eza/fzf/bat survive in Windows PowerShell 5.1 too
$OutputEncoding = [Console]::InputEncoding = [Console]::OutputEncoding = New-Object System.Text.UTF8Encoding $false

$env:FZF_DEFAULT_OPTS = @(
    "--height=45% --layout=reverse --border=rounded --info=inline-right"
    "--prompt='$([char]0x276F) ' --pointer='$([char]0x258C)' --marker='+'"
    "--color=bg+:#161A28,fg:#D6D9E6,fg+:#F4F0E6,hl:#EEB640,hl+:#FFD27A,border:#3A3F58"
    "--color=prompt:#F4C42C,pointer:#E838B6,marker:#5CC77A,info:#5A607A,spinner:#7DB0FF,header:#7DB0FF,query:#F4F0E6"
) -join " "
$global:TPFzfSkip = ".git,node_modules,AppData,scoop,.cache,__pycache__,.gradle,.m2,target,build,dist"
$env:BAT_THEME = "ansi"   # uses the terminal palette = Pond Night
$env:BAT_STYLE = "numbers,changes,header-filename,grid"

# eza: file lists (plain `ls` stays PowerShell's Get-ChildItem, so pipelines keep working)
$global:TPEza = "--icons=auto", "--git", "--group-directories-first", "--time-style=relative", "--no-permissions", "--no-user", "--color-scale=size"
# (eza 0.23 on Windows prints nothing without a path argument, so default to ".")
function global:TP-Paths($a) { if (@($a | Where-Object { "$_" -notlike '-*' }).Count) { $a } else { @($a) + '.' } }
function global:ll { eza -l @global:TPEza @(TP-Paths $args) }
function global:la { eza -la @global:TPEza @(TP-Paths $args) }
function global:lt { eza --tree --level=2 --icons=auto --git-ignore --group-directories-first @(TP-Paths $args) }

# zoxide without its own prompt wrapper (it would make every command look successful to
# starship); prompt.ps1 runs `zoxide add` itself whenever the folder changes.
# zoxide's own functions are only loaded on the first `z` / `zi` (saves ~80 ms per tab).
$global:TPShims = Join-Path $env:USERPROFILE "scoop\shims"
# is a tool installed? (scoop shim = fast check; otherwise anywhere on PATH)
function global:TP-Has([string]$exe) {
    [IO.File]::Exists((Join-Path $global:TPShims "$exe.exe")) -or [bool](Get-Command "$exe.exe" -ErrorAction SilentlyContinue)
}
if (TP-Has "zoxide") {
    $global:TPZoxide = $true
    function global:TP-ZoxideLoad {
        Remove-Item Function:\z, Function:\zi -ErrorAction SilentlyContinue
        Invoke-Expression ((zoxide init powershell --hook none) -join "`n")
    }
    function global:z { TP-ZoxideLoad; __zoxide_z @args }
    function global:zi { TP-ZoxideLoad; __zoxide_zi @args }
}

# fzf key bindings
if (TP-Has "fzf") {
    Set-PSReadLineKeyHandler -Chord Ctrl+r -BriefDescription FuzzyHistory -ScriptBlock {
        $line = $null; $cursor = $null
        [Microsoft.PowerShell.PSConsoleReadLine]::GetBufferState([ref]$line, [ref]$cursor)
        $path = (Get-PSReadLineOption).HistorySavePath
        $hist = if (Test-Path $path) { [IO.File]::ReadAllLines($path) } else { @() }
        [array]::Reverse($hist)
        $seen = New-Object 'System.Collections.Generic.HashSet[string]'
        $items = foreach ($h in $hist) { if ($h.Trim() -and -not $h.EndsWith('`') -and $seen.Add($h)) { $h } }
        $pick = $items | fzf --scheme=history --no-sort --query "$line" --header "Verlauf  (Enter = einsetzen)"
        if ($pick) { [Microsoft.PowerShell.PSConsoleReadLine]::RevertLine(); [Microsoft.PowerShell.PSConsoleReadLine]::Insert($pick) }
        [Microsoft.PowerShell.PSConsoleReadLine]::InvokePrompt()
    }
    Set-PSReadLineKeyHandler -Chord Ctrl+t -BriefDescription FuzzyFile -ScriptBlock {
        $pick = @(fzf -m --walker=file,dir,follow,hidden --walker-skip=$global:TPFzfSkip --header "Dateien  (Tab = mehrere)")
        if ($pick.Count) {
            $text = ($pick | ForEach-Object { if ($_ -match '\s') { "'$_'" } else { $_ } }) -join " "
            [Microsoft.PowerShell.PSConsoleReadLine]::Insert($text)
        }
        [Microsoft.PowerShell.PSConsoleReadLine]::InvokePrompt()
    }
    Set-PSReadLineKeyHandler -Chord Alt+c -BriefDescription FuzzyCd -ScriptBlock {
        $pick = fzf --walker=dir,follow,hidden --walker-skip=$global:TPFzfSkip --header "Ordner wechseln"
        if ($pick) { Set-Location -LiteralPath $pick }
        [Microsoft.PowerShell.PSConsoleReadLine]::InvokePrompt()
    }
}
