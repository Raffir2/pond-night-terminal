# Pond Night Terminal

*A ready-made Windows Terminal setup: ASCII animals swimming behind your text (pixel shader),
the "Pond Night" colour scheme, a Starship prompt showing your Claude usage, and a Claude Code
status line with 5h/weekly limits. One-click installer, no admin rights, everything adjustable
with `animals set ...`. Documentation below is in German.*

**macOS:** there is a Mac edition for Ghostty + zsh in [`mac/`](mac/README.md) — same animals, same
prompt, same `animals` command.

**macOS:** Eine Mac-Version für Ghostty + zsh liegt im Ordner [`mac/`](mac/README.md) – dieselben
Tiere, derselbe Prompt, derselbe Befehl `animals`. Alles Folgende beschreibt die Windows-Version.

Ein fertiges Terminal-Setup für **Windows Terminal + PowerShell + Claude Code**:

- **ASCII-Tiere im Hintergrund** – Koi, Quallen, Schmetterlinge, Libellen, Frösche, Kraniche und
  Krabben ziehen hinter dem Text durchs Fenster. Sie weichen dem Text aus, wechseln alle
  15 Minuten und pausieren von selbst, wenn ein Spiel im Vordergrund ist, das Terminal
  minimiert ist oder der Laptop auf Akku läuft.
- **Farbschema „Pond Night“** – dunkles Schema, Fensterfarben und Schrift (Cascadia Code NF)
  passend zu den Tieren.
- **Prompt mit Claude-Verbrauch** – zweizeiliger Starship-Prompt: links Ordner, Git-Status und
  Laufzeit, rechts dein Claude-Verbrauch (5-Stunden-Fenster und Woche, jeweils mit Reset-Zeit)
  und die Uhrzeit. Der Pfeil hat die Farbe des Tiers, das gerade schwimmt, und wird rot, wenn
  ein Befehl fehlschlägt.
- **Statuszeile in Claude Code** – unten in Claude Code steht dauerhaft:
  Konto · Modell · Kontext-% · 5h-% · Wochen-% (mit Reset-Zeiten) · Ordner.
- **Benachrichtigungen** – Windows-Meldung mit Ton, wenn Claude fertig ist oder eine Rückfrage
  hat (nur wenn du gerade nicht aufs Terminal schaust), und einmal, wenn ein Limit fast
  erreicht ist.
- **Sparsam, wenn du willst** – drei Bewegungsmodi: `smooth` (flüssig, kostet Grafikleistung),
  `eco` (die Tiere bewegen sich, sobald das Terminal ohnehin neu zeichnet – kostet praktisch
  nichts) und `still` (Standbild).
- **Komfort-Tools** – `z` (Ordner-Sprung), Strg+R (Verlauf durchsuchen), Strg+T (Dateien
  suchen), `ll`/`la`/`lt` (Dateilisten mit Icons), `bat` (Dateien farbig anzeigen),
  Befehlsvorschläge aus dem Verlauf.
- **Alles einstellbar** – Stärke, Anzahl und Tempo der Tiere, welche Tiere mitmachen, wann
  pausiert wird, was in der Statuszeile steht, Benachrichtigungen: ein Befehl,
  `animals set <name> <wert>`.

So sieht der Prompt aus (die Symbole sind hier durch einfache Zeichen ersetzt):

```
╭─ ~/projekte/app  main ~2 ?1                      ✻ 5h 7% ↻ 21:30 · wk 81% ↻ Di 08:00   17:58
╰─❯
```

Und die Statuszeile unten in Claude Code:

```
alex · Fable 5.2 high · ctx 37% · 5h 62% ↻ 19:27 · wk 88% ↻ Do 17:57 · mein-projekt
```

Prozentwerte sind grün unter 60 %, gelb ab 60 %, rot ab 85 % (einstellbar).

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

Der Installer kann beliebig oft erneut laufen (z. B. nach einem Update dieses Pakets); deine
Einstellungen (`config.json`) bleiben dabei erhalten.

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
| Aufgabenplanung | Aufgabe `TerminalAnimalsRotate`: startet jede Minute das winzige `TaTick.exe` (siehe „Was es kostet“) |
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
animals off / on        aus / an   (aus = kein Shader, keine Hintergrundaufgabe: null Kosten)
animals rotate          regelmäßig ein anderes Tier (Standard)
animals koi             bei einem bleiben: butterfly koi jellyfish dragonfly frog crane crab
animals next            jetzt zum nächsten
animals snooze 30       30 Minuten ausblenden (animals snooze off = sofort wieder da)
animals doctor          prüft alle Teile des Setups und nennt zu jedem Problem die Abhilfe
animals update          neueste Version von GitHub holen (Einstellungen bleiben)
animals help            alle Befehle
```

Mit der Tab-Taste werden Befehle, Einstellungsnamen und Werte vervollständigt
(`animals set mo` + Tab → `motion`, noch einmal Tab → `smooth` / `eco` / `still`).

### Einstellungen

```
animals config                  alle Einstellungen mit aktuellem Wert (* = von dir geändert)
animals set <name> <wert>       ändern, z. B.  animals set motion eco
animals reset <name>            eine zurück auf Standard   (animals reset = alle)
animals preset <name>           fertige Bündel: calm, lively, faint, saver
```

Änderungen wirken sofort, ohne Neustart. Gespeichert wird nur, was vom Standard abweicht, in
`terminal-animals\config.json`.

| Name | Standard | Bedeutung |
|---|---|---|
| `motion` | smooth | `smooth` = flüssig, jedes Bild neu (Grafiklast); `eco` = bewegt sich, wenn das Terminal ohnehin neu zeichnet (Cursor-Blinken, Tippen, Ausgabe) – praktisch kostenlos; `still` = Standbild, bei jedem Tierwechsel ein neues |
| `intensity` | 0.62 | wie stark die Tiere durchscheinen (0–1) |
| `density` | 0.7 | wie viele Tiere (1 = wie im Original) |
| `speed` | 1 | wie schnell sie sich bewegen |
| `text-halo` | 0.9 | wie stark sie neben Text verblassen (0 = gar nicht, 1 = ganz) |
| `rotation` | all | welche Tiere beim Wechsel mitmachen, z. B. `animals set rotation koi frog crane` |
| `rotation-order` | sequence | Reihenfolge beim Wechsel: `sequence` oder `random` |
| `rotate-minutes` | 15 | Minuten zwischen zwei Tieren |
| `gamemode` | on | pausieren, solange ein Spiel / eine Vollbild-App vorn ist |
| `pause-hidden` | on | pausieren, solange alle Terminal-Fenster minimiert sind |
| `pause-battery` | on | pausieren, solange der PC auf Akku läuft |
| `pause-idle` | 0 | pausieren nach so vielen Minuten ohne Eingabe (0 = nie) |
| `prompt-git` | full | Git im Prompt: `full` = Zweig + Status, `branch` = nur Zweig (schneller), `off` = gar nicht (am schnellsten) |
| `prompt-time` | on | Uhrzeit im Prompt |
| `usage-prompt` | on | Claude-Verbrauch im Prompt anzeigen |
| `warn` / `hot` | 60 / 85 | ab wie viel Prozent die Zahlen gelb / rot werden (Prompt und Statuszeile) |
| `statusline` | account,model,context,5h,week,folder | Teile der Claude-Code-Statuszeile, in dieser Reihenfolge – z. B. ohne Kontonamen: `animals set statusline model context 5h week folder` |
| `notify` | all | Benachrichtigungen: `all` = fertig + Rückfragen, `ask` = nur Rückfragen, `off` |
| `notify-sound` | on | Ton bei Benachrichtigungen |
| `notify-usage` | on | einmal melden, wenn das 5-Stunden- oder Wochenlimit die rote Schwelle (`hot`) überschreitet; erneut erst im nächsten Fenster |
| `language` | auto | Sprache der Benachrichtigungen: `auto` (wie Windows), `de`, `en` |

Die Bündel von `animals preset`:

| Name | setzt |
|---|---|
| `calm` | intensity 0.45, density 0.5, speed 0.7 |
| `lively` | intensity 0.7, density 1.2, speed 1.3 |
| `faint` | intensity 0.3, text-halo 1 |
| `saver` | motion eco, pause-idle 10 |

Ein paar Beispiele:

```
animals set motion eco          fast keine Grafiklast mehr
animals set intensity 0.35      dezenter
animals set density 1.5         mehr Tiere
animals set rotation koi jellyfish
animals set pause-idle 10       nach 10 Minuten Abwesenheit pausieren
animals set prompt-git branch   schnellerer Prompt in Git-Ordnern
animals set notify ask          nur melden, wenn Claude etwas von dir braucht
```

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

## Was es kostet

Gemessen auf einem Desktop-PC mit dedizierter Grafikkarte und 144-Hz-Monitor, Terminal-Fenster
etwa 1100 × 600 Pixel; auf anderen Rechnern und bei größeren Fenstern weichen die Zahlen ab.

| Bewegungsmodus | GPU-Last von Windows Terminal | Leistungsaufnahme der Grafikkarte |
|---|---|---|
| Tiere aus | unter 1 % | 42 W (Leerlauf) |
| `smooth` | 24–36 % | 58–88 W |
| `eco` | unter 2 % | 42 W |
| `still` | unter 2 % | 42 W |

`smooth` ist der Standard, weil es am schönsten aussieht: Windows Terminal zeichnet dann jedes
Bild neu (144-mal pro Sekunde auf einem 144-Hz-Monitor) und rechnet dabei jedes Mal alle Tiere
durch. Bei `eco` wird kein einziges Bild extra gezeichnet – die Tiere rücken weiter, sobald das
Terminal ohnehin neu zeichnet: mit jedem Cursor-Blinken (etwa zweimal pro Sekunde), beim Tippen
und bei jeder Ausgabe. Während ein Programm Ausgabe schreibt, wirkt das flüssig; an der ruhenden
Eingabezeile bewegen sie sich in kleinen Schritten, und wo sich im Fenster gar nichts tut
(etwa ohne Fokus, wenn der Cursor nicht blinkt), stehen sie still, bis wieder etwas passiert.
Wer Strom, Lüfterlärm oder Akku sparen will: `animals set motion eco`.

| Teil | Kosten | Stellschraube |
|---|---|---|
| Tiere pausiert | nichts – der Shader ist dann ganz abgeschaltet | `gamemode`, `pause-hidden`, `pause-battery`, `pause-idle`, `animals snooze` |
| Hintergrundaufgabe | einmal pro Minute `TaTick.exe`, etwa 60 ms Rechenzeit; PowerShell startet nur, wenn wirklich etwas zu tun ist (pausieren, fortsetzen, Tier wechseln). Bei `animals off` ist die Aufgabe deaktiviert. | – |
| Prompt | pro Eingabezeile ein Start von `starship`: etwa 30–70 ms in normalen Ordnern; in Git-Ordnern etwa 170 ms mit `prompt-git full`, 100 ms mit `branch`, 45 ms mit `off` | `animals set prompt-git branch` oder `off` |
| Neuer Tab | etwa 0,5–0,8 s für das Profil, davon das meiste PowerShells eigene Zeilenbearbeitung (PSReadLine) | – |
| Statuszeile | ein Start von `node` pro Aktualisierung (knapp 100 ms), geschrieben wird nur bei geänderten Zahlen | – |

Solange pausiert ist, beobachtet `TaTick.exe` im Zwei-Sekunden-Takt, ob der Grund noch besteht:
Holst du das Terminal wieder hervor oder beendest das Spiel, sind die Tiere nach etwa zwei
Sekunden zurück. Das Pausieren selbst greift innerhalb einer Minute.

## Anpassen über die Einstellungen hinaus

| Was | Wo |
|---|---|
| Prompt (Aufbau, Farben, Symbole) | `starship.toml` |
| Farben der Befehlszeile | unten in `prompt.ps1` |
| Terminal-Farben | Schema „Pond Night“ in den Windows-Terminal-Einstellungen |
| Texte der Benachrichtigungen | `claude\notify.mjs` |
| Feinheiten der Tiere (Einblendzeit, Obergrenze) | oben in `animals-core.hlsl` – danach `animals next` |

Alle Dateien liegen in `%USERPROFILE%\terminal-animals\`. Ein erneuter Lauf des Installers oder
`animals update` überschreibt sie (außer `config.json`) – eigene Änderungen an den Dateien
vorher sichern.

Für eigene Ergänzungen, die Updates überleben, gibt es zwei Dateien, die nie mitgeliefert und
nie überschrieben werden:

- `local.ps1` (neben `prompt.ps1`) wird in jedem interaktiven Terminal geladen: eigene Aliase,
  Funktionen, Farben. Definiert sie eine Funktion `TP-LocalUsage`, kann der Prompt Verbrauchszahlen aus
  einer weiteren Quelle zeigen, wenn die neuer sind als die von Claude Code.
- `claude\local.mjs` (neben `statusline.mjs`) darf `usageFallback({ account })` exportieren; die
  Statuszeile fragt sie, solange Claude Code selbst noch keine Limits liefert.

## Wenn etwas nicht stimmt

Erster Schritt bei jedem Problem: **`animals doctor`**. Der Befehl prüft Windows Terminal,
Shader, Schrift, Hintergrundaufgabe, PowerShell-Profil, Programme und die Claude-Code-Einträge
und schreibt zu jedem Fund, was zu tun ist.

**Kästchen statt Symbolen im Prompt** – die Schrift fehlt oder ist nicht eingestellt. Windows
Terminal komplett neu starten; sonst in den Einstellungen unter *Standardwerte → Darstellung →
Schriftart* „Cascadia Code NF“ wählen. Schrift nachinstallieren:
`scoop bucket add nerd-fonts`, dann `scoop install nerd-fonts/Cascadia-Code`.

**Keine Tiere** – `animals` zeigt den Status und, falls pausiert, den Grund (Spiel, minimiert,
Akku, abwesend); `animals on` schaltet ein. Windows Terminal muss Version 1.22 oder neuer sein.
Fehler der Hintergrundaufgabe stehen in `terminal-animals\animals.log`. Ohne
Grafikbeschleunigung (manche Remote-Desktop-Sitzungen, virtuelle Maschinen) lädt Windows
Terminal unter Umständen keine Shader.

**Die Tiere verschwinden auf dem Laptop** – auf Akku wird pausiert. Abschalten:
`animals set pause-battery off`.

**Der Prompt sieht aus wie vorher** – das Profil wird nicht geladen. In PowerShell
`Get-ExecutionPolicy -List` prüfen; steht überall `Undefined` oder `Restricted`:
`Set-ExecutionPolicy -Scope CurrentUser RemoteSigned`. Wurde das ZIP mit einem anderen Programm
entpackt und die Dateien gelten als „blockiert“: Installer noch einmal laufen lassen.

**Kein Verbrauch im Prompt / in der Statuszeile** – Claude Code starten und eine Nachricht
senden. Bleibt die Statuszeile ganz leer: `node --version` muss in einem neuen Terminal
funktionieren (sonst `scoop install nodejs-lts` und Installer erneut starten).

**Keine Benachrichtigungen** – sie kommen absichtlich nicht, wenn Windows Terminal vorn ist und
du in der letzten Minute aktiv warst. Sonst `animals config` prüfen (`notify`) und in den
Windows-Einstellungen unter *System → Benachrichtigungen*, dass „Windows PowerShell“ Meldungen
zeigen darf und „Nicht stören“ aus ist.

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
  animals.ps1                   der Befehl `animals`: Tiere, Einstellungen, Einrichtung
  tick.vbs                      Ersatz-Starter für den minütlichen Check, falls TaTick.exe
                                nicht gebaut werden konnte
  profile-snippet.ps1           wird vom PowerShell-Profil geladen
  prompt.ps1                    Verbrauch + Pfeilfarbe für den Prompt, Farben der Befehlszeile
  tools.ps1                     z, Strg+R, Strg+T, ll ...
  starship.toml                 Aufbau und Farben des Prompts
  wt-look.ps1                   trägt Schema/Thema/Schrift in Windows Terminal ein
  claude\statusline.mjs         Statuszeile für Claude Code (+ Warnung bei fast erreichtem Limit)
  claude\notify.mjs             Benachrichtigungen (Hook für Claude Code)
  claude\toast.mjs, toast.ps1   zeigen die Windows-Meldung an
  VERSION                       Versionsnummer (für `animals update`)
  claude\settings-merge.mjs     trägt beides in ~/.claude/settings.json ein
  LICENSE-ascii-animals         Lizenz der Vorlage
```

Das Paket enthält keine Konten, Zugangsdaten oder persönlichen Pfade. Es wird kein fertiges
Programm mitgeliefert: `TaTick.exe` und `TaHelper.dll` (erkennen Leerlauf, Vollbild-Apps,
minimierte Fenster und Akkubetrieb) werden bei der Installation aus dem C#-Quelltext in
`animals.ps1` auf deinem Rechner gebaut – der Quelltext steht dort offen zum Nachlesen.

## Dank und Lizenz

Frei nutzbar unter der **MIT-Lizenz** (siehe `LICENSE`): benutzen, ändern, weitergeben – alles
erlaubt, ohne Gewähr.

Die Tiere sind eine Portierung von **ascii-animals** (DesignerStephen1 / drewdi, MIT-Lizenz,
siehe `files\LICENSE-ascii-animals`) von einer Canvas-Simulation auf einen Pixel-Shader für
Windows Terminal. Verwendet werden außerdem starship, zoxide, fzf, eza, bat und Cascadia Code –
jeweils eigene Open-Source-Projekte, die der Installer nur herunterlädt.
