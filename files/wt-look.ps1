<#
  Adds the "Pond Night" look to Windows Terminal's settings.json (or takes it out again):
  colour scheme, window theme, font, padding, cursor and (optionally) PowerShell 7 as the
  default profile. A copy of the file is saved to .\backups first.

    wt-look.ps1 -Path <settings.json> [-Pwsh <path to pwsh.exe>]
    wt-look.ps1 -Path <settings.json> -Remove

  Note: the file is rewritten as plain JSON, so comments in it are not supported (the
  script stops without changing anything if the file does not parse).
#>
param(
    [Parameter(Mandatory = $true)][string]$Path,
    [string]$Pwsh = "",
    [switch]$Remove
)
$ErrorActionPreference = "Stop"

$SchemeName = "Pond Night"
$ThemeName = "Pond"
$FontFace = "Cascadia Code NF"
$PwshGuid = "{7f3c9a52-5d1e-4b8a-9c64-2e0d4a6b1f07}"
$Look = [ordered]@{ padding = "14, 10, 14, 10"; cursorShape = "bar"; intenseTextStyle = "bright" }

$Scheme = [pscustomobject][ordered]@{
    name = $SchemeName
    background = "#0A0B12"; foreground = "#D6D9E6"; cursorColor = "#F4C42C"; selectionBackground = "#2A3350"
    black = "#1A1C28"; red = "#DE4228"; green = "#5CC77A"; yellow = "#EEB640"
    blue = "#3287FF"; purple = "#E838B6"; cyan = "#6EC4DC"; white = "#C9CCD9"
    brightBlack = "#5A607A"; brightRed = "#FF6E52"; brightGreen = "#8CE6A4"; brightYellow = "#FFD27A"
    brightBlue = "#7DB0FF"; brightPurple = "#FF8AD8"; brightCyan = "#8FE3EE"; brightWhite = "#F4F0E6"
}
$Theme = [pscustomobject][ordered]@{
    name = $ThemeName
    window = [pscustomobject][ordered]@{ applicationTheme = "dark"; useMica = $false }
    tabRow = [pscustomobject][ordered]@{ background = "#0A0B12FF"; unfocusedBackground = "#0A0B12FF" }
    tab = [pscustomobject][ordered]@{ background = "#161A28FF"; unfocusedBackground = "#0A0B12FF"; showCloseButton = "hover" }
}

function Has($o, [string]$n) { return ($null -ne $o) -and ($null -ne $o.PSObject.Properties[$n]) }
function Set-Prop($o, [string]$n, $v) {
    if (Has $o $n) { $o.$n = $v } else { $o | Add-Member -NotePropertyName $n -NotePropertyValue $v }
}
function Remove-Prop($o, [string]$n) { if (Has $o $n) { $o.PSObject.Properties.Remove($n) } }

$raw = [IO.File]::ReadAllText($Path, [Text.Encoding]::UTF8)
try { $j = $raw | ConvertFrom-Json } catch { throw "settings.json could not be read as JSON (comments in it?): $_" }
if ($null -eq $j) { throw "settings.json is empty" }

# profiles = { defaults: {...}, list: [...] }   (very old files have just the list)
if (-not (Has $j "profiles")) { Set-Prop $j "profiles" ([pscustomobject]@{ defaults = [pscustomobject]@{}; list = @() }) }
if ($j.profiles -is [array]) { $j.profiles = [pscustomobject]@{ defaults = [pscustomobject]@{}; list = @($j.profiles) } }
if (-not (Has $j.profiles "defaults") -or $null -eq $j.profiles.defaults) { Set-Prop $j.profiles "defaults" ([pscustomobject]@{}) }
if (-not (Has $j.profiles "list") -or $null -eq $j.profiles.list) { Set-Prop $j.profiles "list" @() }
$d = $j.profiles.defaults

$schemes = @(); if (Has $j "schemes") { $schemes = @($j.schemes | Where-Object { $_ -and $_.name -ne $SchemeName }) }
$themes = @(); if (Has $j "themes") { $themes = @($j.themes | Where-Object { $_ -and $_.name -ne $ThemeName }) }
$list = @($j.profiles.list | Where-Object { $_ })

if ($Remove) {
    if ((Has $d "colorScheme") -and $d.colorScheme -eq $SchemeName) { Remove-Prop $d "colorScheme" }
    if ((Has $d "font") -and (Has $d.font "face") -and $d.font.face -eq $FontFace) { Remove-Prop $d "font" }
    foreach ($k in $Look.Keys) { if ((Has $d $k) -and $d.$k -eq $Look[$k]) { Remove-Prop $d $k } }
    if ((Has $j "theme") -and $j.theme -eq $ThemeName) { Remove-Prop $j "theme" }
    $list = @($list | Where-Object { -not ((Has $_ "guid") -and $_.guid -eq $PwshGuid) })
    if ((Has $j "defaultProfile") -and $j.defaultProfile -eq $PwshGuid) {
        Remove-Prop $j "defaultProfile"
        $first = $list | Where-Object { (Has $_ "guid") -and -not ((Has $_ "hidden") -and $_.hidden) } | Select-Object -First 1
        if ($first) { Set-Prop $j "defaultProfile" $first.guid }
    }
} else {
    Set-Prop $d "colorScheme" $SchemeName
    if ((Has $d "font") -and $d.font) { Set-Prop $d.font "face" $FontFace }   # keeps your font size
    else { Set-Prop $d "font" ([pscustomobject][ordered]@{ face = $FontFace; size = 12 }) }
    foreach ($k in $Look.Keys) { Set-Prop $d $k $Look[$k] }
    $schemes += $Scheme
    $themes += $Theme
    Set-Prop $j "theme" $ThemeName

    if ($Pwsh) {
        # PowerShell 7 as the default profile: the one Windows Terminal found by itself, or our own entry
        $own = $list | Where-Object { (Has $_ "guid") -and $_.guid -eq $PwshGuid } | Select-Object -First 1
        $auto = $list | Where-Object { (Has $_ "source") -and $_.source -eq "Windows.Terminal.PowershellCore" -and -not ((Has $_ "hidden") -and $_.hidden) } | Select-Object -First 1
        if ($own) { Set-Prop $own "commandline" "`"$Pwsh`" -NoLogo"; Set-Prop $j "defaultProfile" $PwshGuid }
        elseif ($auto) { Set-Prop $j "defaultProfile" $auto.guid }
        else {
            $list = @([pscustomobject][ordered]@{ guid = $PwshGuid; name = "PowerShell 7"; commandline = "`"$Pwsh`" -NoLogo"; hidden = $false }) + $list
            Set-Prop $j "defaultProfile" $PwshGuid
        }
    }
}
Set-Prop $j "schemes" $schemes
Set-Prop $j "themes" $themes
$j.profiles.list = $list

$new = ConvertTo-Json -InputObject $j -Depth 64
try { $null = $new | ConvertFrom-Json } catch { throw "refusing to write settings.json: result would not be valid JSON ($_)" }

$backupDir = Join-Path $PSScriptRoot "backups"
[void][IO.Directory]::CreateDirectory($backupDir)
$bak = Join-Path $backupDir ("wt-settings-" + (Get-Date -Format "yyyyMMdd-HHmmss") + ".json")
Copy-Item -LiteralPath $Path -Destination $bak
[IO.File]::WriteAllText($Path, $new, (New-Object Text.UTF8Encoding $false))
"Windows Terminal: look $(if ($Remove) { 'removed' } else { 'applied' }) (backup: $bak)"
