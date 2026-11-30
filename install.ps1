<#
  Pond Night Terminal - Installer

  Richtet ein: ASCII-Tiere im Hintergrund von Windows Terminal, Farbschema "Pond Night",
  Starship-Prompt mit Claude-Verbrauch, Komfort-Tools und die Claude-Code-Statuszeile.
  Alles ohne Adminrechte, nur für den aktuellen Benutzer. Details: README.md

    install.cmd                       Doppelklick, alles mit Rückfragen
    install.ps1 -Yes                  ohne Rückfragen
    install.ps1 -NoTools              keine Programme installieren (scoop, starship, Schrift ...)
    install.ps1 -NoClaude             Claude-Code-Statuszeile + Benachrichtigungen auslassen
    install.ps1 -NoNotify             nur die Benachrichtigungen auslassen
    install.ps1 -KeepShell            Standardprofil von Windows Terminal nicht auf PowerShell 7 stellen
    install.ps1 -InstallDir D:\pond   anderer Zielordner (Standard: %USERPROFILE%\terminal-animals)
#>
param(
    [string]$InstallDir = (Join-Path $env:USERPROFILE "terminal-animals"),
    [switch]$NoTools,
    [switch]$NoClaude,
    [switch]$NoNotify,
    [switch]$KeepShell,
    [switch]$NoLook,      # Farbschema/Schrift von Windows Terminal nicht anfassen
    [switch]$Update,      # von `animals update`: nur Dateien erneuern, mit den Entscheidungen der ersten Installation
    [switch]$Yes
)
$ErrorActionPreference = "Stop"

# Der Installer läuft immer in Windows PowerShell 5.1 (gibt es auf jedem Windows). Aus PowerShell 7
# gestartet: dort neu starten. Und den Modulpfad auf den von 5.1 setzen - von PowerShell 7 geerbt
# fände Windows PowerShell seine eigenen Module nicht.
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

$Src = Join-Path $PSScriptRoot "files"

# Was bei der ersten Installation gewählt wurde, merkt sich install.json; ein Update hält sich daran
# und lässt Programme, Aussehen und Rückfragen weg.
$OptFile = Join-Path $InstallDir "install.json"
if ($Update) {
    $Yes = $true; $NoTools = $true; $NoLook = $true
    if (Test-Path $OptFile) {
        try { $o = Get-Content $OptFile -Raw | ConvertFrom-Json; if ($o.noClaude) { $NoClaude = $true }; if ($o.noNotify) { $NoNotify = $true } } catch { }
    }
}

function Step([string]$t) { Write-Host ""; Write-Host "== $t" -ForegroundColor Cyan }
function Info([string]$t) { Write-Host "   $t" }
function Warn([string]$t) { Write-Host "   ! $t" -ForegroundColor Yellow }
function Have([string]$c) { return [bool](Get-Command $c -ErrorAction SilentlyContinue) }
function Ask([string]$q) {
    if ($Yes) { return $true }
    $a = Read-Host "   $q [J/n]"
    return ($a -eq "" -or $a -match '^[jJyY]')
}
function Scoop-Run { & cmd.exe /c "scoop $args" | ForEach-Object { Info $_ } }

Write-Host "Pond Night Terminal" -ForegroundColor Yellow
if (-not (Test-Path (Join-Path $Src "animals.ps1"))) { throw "Ordner 'files' fehlt neben install.ps1 - bitte das ZIP zuerst komplett entpacken." }

# -- 1. Windows Terminal ---------------------------------------------------------------
Step "Windows Terminal"
$WtSettings = $env:TERMINAL_ANIMALS_SETTINGS
if (-not $WtSettings) {
    $WtSettings = @(
        "Packages\Microsoft.WindowsTerminal_8wekyb3d8bbwe\LocalState\settings.json",
        "Packages\Microsoft.WindowsTerminalPreview_8wekyb3d8bbwe\LocalState\settings.json",
        "Microsoft\Windows Terminal\settings.json"
    ) | ForEach-Object { Join-Path $env:LOCALAPPDATA $_ } | Where-Object { Test-Path $_ } | Select-Object -First 1
}
if (-not $WtSettings -or -not (Test-Path $WtSettings)) {
    Warn "Windows Terminal wurde nicht gefunden (keine settings.json)."
    Info "Installieren:  winget install Microsoft.WindowsTerminal   (oder aus dem Microsoft Store)"
    Info "Danach einmal starten, schließen und diesen Installer erneut ausführen."
    exit 1
}
Info "Einstellungen: $WtSettings"

# -- 2. Programme ----------------------------------------------------------------------
$ScoopRoot = if ($env:SCOOP) { $env:SCOOP } else { Join-Path $env:USERPROFILE "scoop" }
if (-not $NoTools) {
    Step "Programme (über scoop, ohne Adminrechte)"
    if (-not (Have "scoop")) {
        if (Ask "Der Paketmanager scoop fehlt. Jetzt installieren (lädt https://get.scoop.sh)?") {
            try { Invoke-RestMethod -Uri "https://get.scoop.sh" | Invoke-Expression }
            catch { Warn "scoop ließ sich nicht installieren: $_" }
            $shims = Join-Path $ScoopRoot "shims"
            if ((Test-Path $shims) -and ($env:PATH -notlike "*$shims*")) { $env:PATH = "$shims;$env:PATH" }
        }
    }
    if (Have "scoop") {
        if (-not (Have "git")) { Info "git (braucht scoop für zusätzliche Paketquellen) ..."; Scoop-Run install git }
        $want = @("starship", "zoxide", "fzf", "eza", "bat", "pwsh") | Where-Object { -not (Have $_) }
        if (-not $NoClaude -and -not (Have "node")) { $want += "nodejs-lts" }
        if ($want) { Info "installiere: $($want -join ', ')"; Scoop-Run install @want } else { Info "starship, zoxide, fzf, eza, bat, pwsh: schon da" }
        # Schrift mit Symbolen (Nerd Font)
        Add-Type -AssemblyName System.Drawing
        $fonts = (New-Object System.Drawing.Text.InstalledFontCollection).Families | ForEach-Object { $_.Name }
        if ($fonts -contains "Cascadia Code NF") { Info "Schrift Cascadia Code NF: schon da" }
        else {
            if (-not (Test-Path (Join-Path $ScoopRoot "buckets\nerd-fonts"))) { Scoop-Run bucket add nerd-fonts }
            Info "installiere Schrift Cascadia Code NF"; Scoop-Run install nerd-fonts/Cascadia-Code
        }
    } else {
        Warn "Ohne scoop: bitte selbst installieren - starship, Schrift 'Cascadia Code NF', optional zoxide/fzf/eza/bat/pwsh (siehe README)."
    }
}

# -- 3. Dateien ------------------------------------------------------------------------
Step "Dateien nach $InstallDir"
[void](New-Item -ItemType Directory -Force -Path $InstallDir)
Copy-Item -Path (Join-Path $Src "*") -Destination $InstallDir -Recurse -Force
Get-ChildItem $InstallDir -Recurse -File | Unblock-File   # Dateien aus einem heruntergeladenen ZIP gelten sonst als "blockiert"
if (-not $Update) {
    [IO.File]::WriteAllText($OptFile, (ConvertTo-Json ([pscustomobject]@{ noClaude = [bool]$NoClaude; noNotify = [bool]$NoNotify; keepShell = [bool]$KeepShell })), (New-Object Text.UTF8Encoding $false))
}
Info "kopiert (Version $((Get-Content (Join-Path $InstallDir 'VERSION') -Raw).Trim()))"

# -- 4. PowerShell darf eigene Skripte laden -------------------------------------------
Step "PowerShell-Ausführungsrichtlinie"
$policyFix = {
    $eff = Get-ExecutionPolicy -List | Where-Object { $_.Scope -ne "Process" -and $_.ExecutionPolicy -ne "Undefined" } | Select-Object -First 1
    if ($eff -and @("Restricted", "AllSigned") -notcontains "$($eff.ExecutionPolicy)") { "ok ($($eff.ExecutionPolicy))"; return }
    if ($eff -and @("MachinePolicy", "UserPolicy") -contains "$($eff.Scope)") { "BLOCKED: per Gruppenrichtlinie auf $($eff.ExecutionPolicy) festgelegt"; return }
    try { Set-ExecutionPolicy -Scope CurrentUser -ExecutionPolicy RemoteSigned -Force -ErrorAction Stop } catch { }
    "auf RemoteSigned gestellt (nur für dich; lokale Skripte dürfen laufen)"
}
$r = & $policyFix
if ($r -like "BLOCKED*") { Warn "Windows PowerShell: $r - das Profil wird dann nicht geladen." } else { Info "Windows PowerShell: $r" }
$Pwsh = Join-Path $ScoopRoot "apps\pwsh\current\pwsh.exe"
if (-not (Test-Path $Pwsh)) { $g = Get-Command "pwsh.exe" -ErrorAction SilentlyContinue; $Pwsh = if ($g) { $g.Source } else { "" } }
if ($Pwsh) {
    $enc = [Convert]::ToBase64String([Text.Encoding]::Unicode.GetBytes($policyFix.ToString()))
    $r = & $Pwsh -NoProfile -NoLogo -EncodedCommand $enc
    if ("$r" -like "BLOCKED*") { Warn "PowerShell 7: $r" } else { Info "PowerShell 7: $r" }
}

# -- 5. Aussehen von Windows Terminal --------------------------------------------------
if (-not $NoLook) {
    Step "Aussehen (Farbschema, Schrift, Fensterfarben)"
    try {
        $lookArgs = @{ Path = $WtSettings }
        if ($Pwsh -and -not $KeepShell) { $lookArgs.Pwsh = $Pwsh }
        Info (& (Join-Path $InstallDir "wt-look.ps1") @lookArgs)
    } catch {
        Warn "Aussehen nicht eingetragen: $_"
        Warn "Die Tiere und der Prompt funktionieren trotzdem; Farbschema siehe README (Abschnitt 'Von Hand')."
    }
}

# -- 6. Tiere, Hintergrundaufgabe, PowerShell-Profil -----------------------------------
Step "ASCII-Tiere + Prompt"
& powershell.exe -NoProfile -ExecutionPolicy Bypass -File (Join-Path $InstallDir "animals.ps1") install | ForEach-Object { Info $_ }
if ($LASTEXITCODE -ne 0) { Warn "animals install meldet einen Fehler (siehe $InstallDir\animals.log)." }

# -- 7. Claude Code --------------------------------------------------------------------
if (-not $NoClaude) {
    Step "Claude Code (Statuszeile mit Verbrauch, Benachrichtigungen)"
    $claudeDir = if ($env:CLAUDE_CONFIG_DIR) { $env:CLAUDE_CONFIG_DIR } else { Join-Path $env:USERPROFILE ".claude" }
    $merge = Join-Path $InstallDir "claude\settings-merge.mjs"
    if (-not (Test-Path $claudeDir) -and -not (Have "claude")) {
        Info "Claude Code nicht gefunden - übersprungen. Später nachholen mit:"
        Info "  node `"$merge`" install"
    } elseif (-not (Have "node")) {
        Warn "Node.js fehlt (die Statuszeile ist ein Node-Skript). Installieren (scoop install nodejs-lts), dann:"
        Info "  node `"$merge`" install"
    } else {
        $mergeArgs = @($merge, "install"); if ($NoNotify) { $mergeArgs += "--no-notify" }
        & node @mergeArgs | ForEach-Object { Info $_ }
        if ($LASTEXITCODE -ne 0) { Warn "Claude-Einstellungen wurden nicht geändert (siehe Meldung oben)." }
    }
}

# -- fertig ----------------------------------------------------------------------------
Step "Fertig"
if ($Update) { Info "Aktualisiert. Neue Tabs benutzen die neue Version; Claude Code beim nächsten Start."; exit 0 }
Info "Windows Terminal jetzt komplett schließen und neu öffnen."
Info "Befehle:  animals            Status + Hilfe"
Info "          animals off / on   Tiere aus / an"
Info "          animals config     alle Einstellungen (ändern: animals set <name> <wert>)"
Info "          animals doctor     prüft, ob alles richtig eingerichtet ist"
Info "Tipp:     animals set motion eco   - die Tiere bewegen sich dann nur, wenn das Terminal ohnehin"
Info "          neu zeichnet; das kostet praktisch keine Grafikleistung mehr (Standard: smooth)."
Info "          z <ordner>, Strg+R, Strg+T, ll   (siehe README)"
Info "Claude Code neu starten, damit Statuszeile und Benachrichtigungen aktiv werden."
Info "Entfernen: uninstall.cmd"
