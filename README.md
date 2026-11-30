# Pond Night Terminal

*A ready-made Windows Terminal setup: ASCII animals swimming behind your text (pixel shader),
the "Pond Night" colour scheme, a Starship prompt showing your Claude usage, and a Claude Code
status line with 5h/weekly limits. One-click installer, no admin rights. Documentation below
is in German.*

Ein fertiges Terminal-Setup für **Windows Terminal + PowerShell + Claude Code**:

- **ASCII-Tiere im Hintergrund** – Koi, Quallen, Schmetterlinge, Libellen, Frösche, Kraniche und
  Krabben ziehen hinter dem Text durchs Fenster. Sie weichen dem Text aus, wechseln alle
  15 Minuten und pausieren von selbst, wenn ein Spiel im Vordergrund ist.
- **Farbschema „Pond Night“** – dunkles Schema, Fensterfarben und Schrift (Cascadia Code NF)
  passend zu den Tieren.
- **Prompt mit Claude-Verbrauch** – zweizeiliger Starship-Prompt: links Ordner, Git-Status und
  Laufzeit, rechts dein Claude-Verbrauch (5-Stunden-Fenster und Woche, jeweils mit Reset-Zeit)
  und die Uhrzeit. Der Pfeil hat die Farbe des Tiers, das gerade schwimmt, und wird rot, wenn
  ein Befehl fehlschlägt.
- **Statuszeile in Claude Code** – unten in Claude Code steht dauerhaft:
  Konto · Modell · Kontext-% · 5h-% · Wochen-% (mit Reset-Zeiten) · Ordner.
- **Benachrichtigungen** – Windows-Meldung mit Ton, wenn Claude fertig ist oder eine Rückfrage
  hat (nur wenn du gerade nicht aufs Terminal schaust).
- **Komfort-Tools** – `z` (Ordner-Sprung), Strg+R (Verlauf durchsuchen), Strg+T (Dateien
  suchen), `ll`/`la`/`lt` (Dateilisten mit Icons), `bat` (Dateien farbig anzeigen),
  Befehlsvorschläge aus dem Verlauf.

So sieht der Prompt aus (die Symbole sind hier durch einfache Zeichen ersetzt):

```
╭─ ~/projekte/app  main ~2 ?1                      ✻ 5h 7% ↻ 21:30 · wk 81% ↻ Di 08:00   17:58
╰─❯
```

Und die Statuszeile unten in Claude Code:

```
alex · Fable 5.2 high · ctx 37% · 5h 62% ↻ 19:27 · wk 88% ↻ Do 17:57 · mein-projekt
```

Prozentwerte sind grün unter 60 %, gelb ab 60 %, rot ab 85 %.

---

## Voraussetzungen

| Was | Wozu | Woher |
|---|---|---|
| Windows 10 oder 11 | – | – |
| **Windows Terminal** 1.22 oder neuer | Tiere, Farben | Microsoft Store oder `winget install Microsoft.WindowsTerminal` (bei Windows 11 schon dabei) |
| Internet beim Installieren | lädt die Programme unten | – |
| Claude Code (optional) | Statuszeile, Verbrauch, Benachrichtigungen | https://claude.com/claude-code |

Alles andere holt der Installer selbst über den Paketmanager **scoop** (wird ohne Adminrechte
nur für dich installiert, nach Rückfrage): `starship`, die Schrift `Cascadia Code NF`, `zoxide`,
`fzf`, `eza`, `bat`, `pwsh` (PowerShell 7), bei Bedarf `git` und `nodejs-lts`.

Die Verbrauchsanzeige funktioniert nur mit einem Claude-Abo (Pro/Max): nur dort liefert
Claude Code die Zahlen. Mit API-Schlüssel bleibt dieser Teil einfach leer.

## Installation

1. Herunterladen: auf der GitHub-Seite oben der grüne Knopf **Code → Download ZIP**
   (oder `git clone https://github.com/Raffir2/pond-night-terminal`). Das ZIP **komplett
   entpacken** (nicht nur hineinklicken).
2. Windows Terminal mindestens einmal gestartet haben.
3. Doppelklick auf **`install.cmd`**. Falls Windows warnt („Der Computer wurde geschützt“):
   *Weitere Informationen → Trotzdem ausführen*. Adminrechte sind nicht nötig – bitte auch
   nicht „Als Administrator ausführen“.
4. Rückfragen mit Enter bestätigen.
5. Windows Terminal **komplett schließen und neu öffnen**. Claude Code neu starten.

Der Installer kann beliebig oft erneut laufen (z. B. nach einem Update dieses Pakets).

Optionen, falls du nicht alles willst (in einem Terminal im entpackten Ordner):

```
.\install.cmd -NoTools      keine Programme installieren
.\install.cmd -NoClaude     Claude-Code-Teil auslassen
.\install.cmd -NoNotify     nur die Benachrichtigungen auslassen
.\install.cmd -KeepShell    Standardprofil nicht auf PowerShell 7 stellen
.\install.cmd -Yes          ohne Rückfragen
.\install.cmd -InstallDir D:\pond     anderer Zielordner
```

## Was der Installer ändert

Nichts davon braucht Adminrechte, alles betrifft nur dein Benutzerkonto, und von jeder
geänderten Einstellungsdatei liegt vorher eine Kopie in `terminal-animals\backups\`.

| Ort | Änderung |
|---|---|
| `%USERPROFILE%\terminal-animals\` | alle Dateien dieses Setups (ein Ordner, sonst nichts verstreut) |
| Windows Terminal `settings.json` | Farbschema „Pond Night“, Thema „Pond“, Schrift, Randabstand, Cursor; Shader-Pfad für die Tiere; PowerShell 7 als Standardprofil |
| PowerShell-Profil (5.1 und 7) | **eine** Zeile, die `profile-snippet.ps1` lädt |
| Aufgabenplanung | Aufgabe `TerminalAnimalsRotate`: läuft jede Minute unsichtbar für Sekundenbruchteile, wechselt das Tier und pausiert bei Spielen |
| `~/.claude/settings.json` | `statusLine` und je ein Hook bei `Stop` und `Notification`; vorhandene Hooks bleiben erhalten |
| Ausführungsrichtlinie | nur falls PowerShell gar keine Skripte laden darf: `RemoteSigned` für dich |

Dein eigenes `~/.config/starship.toml` wird nicht angefasst; dieses Setup benutzt seine eigene
Datei im Installationsordner.

Hinweis: Die Windows-Terminal-Einstellungen werden dabei als reines JSON neu geschrieben.
Kommentare (`// ...`) in deiner `settings.json` werden nicht unterstützt – dann bricht dieser
eine Schritt ohne Änderung ab, siehe „Von Hand“ unten.

## Bedienung

### Tiere

```
animals                 Status
animals off / on        aus / an   (aus = gar kein Shader, null Kosten)
animals rotate          alle 15 Minuten ein anderes Tier (Standard)
animals koi             bei einem bleiben: butterfly koi jellyfish dragonfly frog crane crab
animals next            jetzt zum nächsten
animals gamemode off    nicht mehr automatisch bei Spielen/Vollbild pausieren
```

Gut zu wissen: Ein animierter Hintergrund lässt Windows Terminal dauerhaft mit der
Bildwiederholrate neu zeichnen, auch minimiert – grob 3–4 Watt und etwas GPU-Last. Deshalb der
Spielmodus: Ist ein Spiel oder eine Vollbild-App vorn (und kein Terminal auf einem anderen
Monitor sichtbar), wird der Shader abgeschaltet und danach wieder eingeschaltet. Auf dem Laptop
im Akkubetrieb lohnt sich `animals off`.

### Tastatur und Befehle

| Eingabe | Wirkung |
|---|---|
| `z teil` | springt in einen Ordner, den du schon besucht hast (`z down` → Downloads) |
| `zi` | dasselbe mit Auswahlliste |
| Strg+R | Befehlsverlauf durchsuchen |
| Strg+T | Datei(en) suchen und Pfad einfügen (Tab = mehrere) |
| Alt+C | in einen Unterordner wechseln |
| `ll` / `la` / `lt` | Dateiliste / mit versteckten / als Baum |
| `bat datei` | Datei mit Farben und Zeilennummern anzeigen |
| → (Pfeil rechts) | grauen Vorschlag aus dem Verlauf übernehmen (PowerShell 7) |

### Die Verbrauchsanzeige

- Claude Code gibt seiner Statuszeile bei jeder Aktualisierung die aktuellen Limits mit. Das
  Skript `claude\statusline.mjs` zeigt sie an und legt sie zusätzlich in
  `~/.claude/usage-live.json` ab.
- Der Prompt liest nur diese Datei. Er ruft nichts im Internet ab und fasst deine Anmeldung
  nicht an.
- Folge: Die Zahlen im Prompt sind so aktuell wie deine letzte Claude-Code-Sitzung. Sind sie
  älter als eine Stunde, erscheinen sie grau mit Altersangabe („vor 3h“). Ist ein Reset-Zeitpunkt
  schon vorbei, zeigt der Prompt 0 %.
- `↻ 21:30` = das 5-Stunden-Fenster wird um 21:30 zurückgesetzt, `↻ Di 08:00` = das Wochenlimit
  am Dienstag um 8 Uhr.
- Vor der ersten Antwort einer Sitzung kennt Claude Code die Limits noch nicht; dann fehlen sie
  kurz.

## Anpassen

| Was | Wo |
|---|---|
| Stärke, Anzahl, Tempo der Tiere, Abstand zum Text | oben in `animals-core.hlsl`: `INTENSITY`, `DENSITY`, `SPEED`, `TEXT_HALO` – danach `animals next` |
| Wechsel-Intervall | `$RotateMinutes` in `animals.ps1` |
| Prompt (Aufbau, Farben, Symbole) | `starship.toml` |
| Farben der Befehlszeile | unten in `prompt.ps1` |
| Terminal-Farben | Schema „Pond Night“ in den Windows-Terminal-Einstellungen |
| Aufbau der Statuszeile | `claude\statusline.mjs` (die Liste `parts` am Ende) |
| Texte der Benachrichtigungen (deutsch) | `claude\notify.mjs` |
| Schwellen für gelb/rot | `TP-Level` in `prompt.ps1`, `pctColor` in `statusline.mjs` |

Alle Dateien liegen in `%USERPROFILE%\terminal-animals\`. Ein erneuter Lauf des Installers
überschreibt sie – eigene Änderungen vorher sichern.

## Wenn etwas nicht stimmt

**Kästchen statt Symbolen im Prompt** – die Schrift fehlt oder ist nicht eingestellt. Windows
Terminal komplett neu starten; sonst in den Einstellungen unter *Standardwerte → Darstellung →
Schriftart* „Cascadia Code NF“ wählen. Schrift nachinstallieren:
`scoop bucket add nerd-fonts`, dann `scoop install nerd-fonts/Cascadia-Code`.

**Keine Tiere** – `animals` zeigt den Status, `animals on` schaltet ein. Windows Terminal muss
Version 1.22 oder neuer sein. Fehler der Hintergrundaufgabe stehen in
`terminal-animals\animals.log`. Ohne Grafikbeschleunigung (manche Remote-Desktop-Sitzungen,
virtuelle Maschinen) lädt Windows Terminal unter Umständen keine Shader.

**Der Prompt sieht aus wie vorher** – das Profil wird nicht geladen. In PowerShell
`Get-ExecutionPolicy -List` prüfen; steht überall `Undefined` oder `Restricted`:
`Set-ExecutionPolicy -Scope CurrentUser RemoteSigned`. Wurde das ZIP mit einem anderen Programm
entpackt und die Dateien gelten als „blockiert“: Installer noch einmal laufen lassen.

**Kein Verbrauch im Prompt / in der Statuszeile** – Claude Code starten und eine Nachricht
senden. Bleibt die Statuszeile ganz leer: `node --version` muss in einem neuen Terminal
funktionieren (sonst `scoop install nodejs-lts` und Installer erneut starten).

**Keine Benachrichtigungen** – sie kommen absichtlich nicht, wenn Windows Terminal vorn ist und
du in der letzten Minute aktiv warst. Sonst in den Windows-Einstellungen unter *System →
Benachrichtigungen* prüfen, dass „Windows PowerShell“ Meldungen zeigen darf und „Nicht stören“
aus ist.

**Der erste neue Tab ist langsam** – einmalig: der Prompt legt sich einen Zwischenspeicher an.

**Zwei Windows Terminals installiert (normal + Preview)** – eingerichtet wird das normale. Für
ein anderes vor dem Installieren die Umgebungsvariable `TERMINAL_ANIMALS_SETTINGS` auf dessen
`settings.json` setzen.

### Von Hand (falls der Schritt „Aussehen“ abbricht)

In Windows Terminal: *Einstellungen → JSON-Datei öffnen*, dann

- unter `"schemes": [ ... ]` das Schema und unter `"themes": [ ... ]` das Thema einfügen – beide
  stehen ausgeschrieben am Anfang von `wt-look.ps1` (`$Scheme`, `$Theme`),
- ganz außen `"theme": "Pond"` setzen,
- in `"profiles": { "defaults": { ... } }` ergänzen:

```json
"colorScheme": "Pond Night",
"font": { "face": "Cascadia Code NF", "size": 12 },
"padding": "14, 10, 14, 10",
"cursorShape": "bar",
"intenseTextStyle": "bright"
```

## Entfernen

Doppelklick auf **`uninstall.cmd`**. Das nimmt die Hintergrundaufgabe, die Shader-Einträge, die
Profilzeile, das Aussehen und die Claude-Code-Einträge wieder heraus (`-KeepLook` behält Farben
und Schrift). Danach kann der Ordner `terminal-animals` gelöscht werden; die Programme bleiben
und lassen sich mit `scoop uninstall starship zoxide fzf eza bat pwsh Cascadia-Code` entfernen.

## Was im Paket steckt

```
install.cmd / install.ps1       Installer
uninstall.cmd / uninstall.ps1   Deinstaller
files\
  animals-core.hlsl             der Shader (alle 7 Tiere)
  glyphs.png                    die ASCII-Zeichen, mit denen der Shader malt
  make_atlas.py                 erzeugt glyphs.png neu (nur nötig, wenn du Zeichen änderst)
  animals.ps1                   der Befehl `animals` + Einrichtung der Hintergrundaufgabe
  tick.vbs                      startet den minütlichen Check ohne aufblitzendes Fenster
  profile-snippet.ps1           wird vom PowerShell-Profil geladen
  prompt.ps1                    Verbrauch + Pfeilfarbe für den Prompt, Farben der Befehlszeile
  tools.ps1                     z, Strg+R, Strg+T, ll ...
  starship.toml                 Aufbau und Farben des Prompts
  wt-look.ps1                   trägt Schema/Thema/Schrift in Windows Terminal ein
  claude\statusline.mjs         Statuszeile für Claude Code
  claude\notify.mjs, toast.ps1  Benachrichtigungen
  claude\settings-merge.mjs     trägt beides in ~/.claude/settings.json ein
  LICENSE-ascii-animals         Lizenz der Vorlage
```

Das Paket enthält keine Konten, Zugangsdaten oder persönlichen Pfade. Es wird kein fertiges
Programm mitgeliefert: Die kleine Hilfsbibliothek (`TaHelper.dll`, erkennt Leerlauf und
Vollbild-Apps) wird bei der Installation aus dem Quelltext in `animals.ps1` auf deinem Rechner
gebaut.

## Dank und Lizenz

Frei nutzbar unter der **MIT-Lizenz** (siehe `LICENSE`): benutzen, ändern, weitergeben – alles
erlaubt, ohne Gewähr.

Die Tiere sind eine Portierung von **ascii-animals** (DesignerStephen1 / drewdi, MIT-Lizenz,
siehe `files\LICENSE-ascii-animals`) von einer Canvas-Simulation auf einen Pixel-Shader für
Windows Terminal. Verwendet werden außerdem starship, zoxide, fzf, eza, bat und Cascadia Code –
jeweils eigene Open-Source-Projekte, die der Installer nur herunterlädt.
