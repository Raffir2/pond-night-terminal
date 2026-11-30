# Shows a Windows toast for notify.mjs, unless you are looking at the terminal right now
# (Windows Terminal in front and you were active in the last minute).
# Games: Windows' own "do not disturb while gaming" holds the toast back and files it in the
# notification centre, so nothing pops over a game.
param([string]$Title = "Claude Code", [string]$Body = "", [string]$Kind = "done")

try {
    # helper built by `animals install` (one folder up); without it the toast simply always shows
    Add-Type -Path (Join-Path (Split-Path $PSScriptRoot) "TaHelper.dll")
    if ([TaHelper]::ForegroundProcess() -eq "WindowsTerminal" -and [TaHelper]::IdleSeconds() -lt 60) { exit 0 }
} catch { }

$esc = { param($s) [Security.SecurityElement]::Escape($s) }
$sound = if ($Kind -eq "ask") { "ms-winsoundevent:Notification.Reminder" } else { "ms-winsoundevent:Notification.Default" }
$xml = @"
<toast>
  <visual><binding template="ToastGeneric">
    <text>$(& $esc $Title)</text>
    <text>$(& $esc $Body)</text>
  </binding></visual>
  <audio src="$sound"/>
</toast>
"@

[void][Windows.UI.Notifications.ToastNotificationManager, Windows.UI.Notifications, ContentType = WindowsRuntime]
[void][Windows.Data.Xml.Dom.XmlDocument, Windows.Data.Xml.Dom.XmlDocument, ContentType = WindowsRuntime]
$doc = New-Object Windows.Data.Xml.Dom.XmlDocument
$doc.LoadXml($xml)
$toast = New-Object Windows.UI.Notifications.ToastNotification $doc
$toast.Tag = "claude-$Kind"; $toast.Group = "claude-code"   # a new one replaces the previous one
# Windows PowerShell's own app id, so no app registration is needed
$app = '{1AC14E77-02E7-4E5D-B744-2EB1AE5198B7}\WindowsPowerShell\v1.0\powershell.exe'
[Windows.UI.Notifications.ToastNotificationManager]::CreateToastNotifier($app).Show($toast)
