<#
  Pond Night Terminal - wieder entfernen

    uninstall.cmd                     alles zurücknehmen (Rückfrage vorher)
    uninstall.ps1 -KeepLook           Farbschema/Schrift in Windows Terminal behalten
    uninstall.ps1 -InstallDir D:\pond falls woanders installiert

  Nimmt zurück: Hintergrundaufgabe, Shader-Einträge, Zeile im PowerShell-Profil, Aussehen in
  Windows Terminal, Statuszeile + Benachrichtigungen in Claude Code.
  Bleibt: der Ordner selbst (mit backups\) und die über scoop installierten Programme.
#>
param(
    [string]$InstallDir = (Join-Path $env:USERPROFILE "terminal-animals"),
    [switch]$KeepLook,
    [switch]$Yes
)
$ErrorActionPreference = "Stop"

# wie der Installer: immer in Windows PowerShell 5.1, mit dessen eigenem Modulpfad
if ($PSVersionTable.PSEdition -eq "Core") {
    $a = @("-NoProfile", "-ExecutionPolicy", "Bypass", "-File", $PSCommandPath)
    foreach ($k in $PSBoundParameters.Keys) {
        $v = $PSBoundParameters[$k]
        if ($v -is [switch]) { if ($v) { $a += "-$k" } } else { $a += "-$k"; $a += "$v" }
    }
    $old = $env:PSModulePath; $env:PSModulePath = $null
    try { & powershell.exe @a } finally { $env:PSModulePath = $old }
    exit $LASTEXITCODE
}
$env:PSModulePath = (@(
    (Join-Path ([Environment]::GetFolderPath("MyDocuments")) "WindowsPowerShell\Modules")
    ([Environment]::GetEnvironmentVariable("PSModulePath", "Machine") -split ";")
    (Join-Path $PSHOME "Modules")
) | ForEach-Object { $_ } | Where-Object { $_ } | Select-Object -Unique) -join ";"

function Info([string]$t) { Write-Host "   $t" }
function Warn([string]$t) { Write-Host "   ! $t" -ForegroundColor Yellow }

Write-Host "Pond Night Terminal entfernen ($InstallDir)" -ForegroundColor Yellow
if (-not (Test-Path (Join-Path $InstallDir "animals.ps1"))) { Warn "Dort ist nichts installiert."; exit 1 }
if (-not $Yes) {
    $a = Read-Host "   Wirklich entfernen? [J/n]"
    if (-not ($a -eq "" -or $a -match '^[jJyY]')) { exit 0 }
}

# Windows Terminal: settings.json (dieselbe Suche wie beim Installieren)
$WtSettings = $env:TERMINAL_ANIMALS_SETTINGS
if (-not $WtSettings) {
    $WtSettings = @(
        "Packages\Microsoft.WindowsTerminal_8wekyb3d8bbwe\LocalState\settings.json",
        "Packages\Microsoft.WindowsTerminalPreview_8wekyb3d8bbwe\LocalState\settings.json",
        "Microsoft\Windows Terminal\settings.json"
    ) | ForEach-Object { Join-Path $env:LOCALAPPDATA $_ } | Where-Object { Test-Path $_ } | Select-Object -First 1
}

# Tiere: Hintergrundaufgabe, Shader-Einträge, Profilzeile
& powershell.exe -NoProfile -ExecutionPolicy Bypass -File (Join-Path $InstallDir "animals.ps1") uninstall | ForEach-Object { Info $_ }

# Aussehen
if (-not $KeepLook -and $WtSettings) {
    try { Info (& (Join-Path $InstallDir "wt-look.ps1") -Path $WtSettings -Remove) }
    catch { Warn "Aussehen nicht zurückgenommen: $_" }
}

# Claude Code
$merge = Join-Path $InstallDir "claude\settings-merge.mjs"
if (Get-Command "node" -ErrorAction SilentlyContinue) {
    & node $merge remove | ForEach-Object { Info $_ }
} else {
    Warn "Node.js nicht gefunden: 'statusLine' und die notify-Hooks bitte von Hand aus ~/.claude/settings.json löschen."
}

# Zwischenspeicher des Prompts
$cache = Join-Path $env:LOCALAPPDATA "terminal-animals"
if (Test-Path $cache) { Remove-Item $cache -Recurse -Force -ErrorAction SilentlyContinue }

Write-Host ""
Info "Erledigt. Windows Terminal und Claude Code neu starten."
Info "Der Ordner $InstallDir (mit backups\) kann jetzt gelöscht werden."
Info "Programme bleiben installiert; bei Bedarf: scoop uninstall starship zoxide fzf eza bat pwsh Cascadia-Code"
