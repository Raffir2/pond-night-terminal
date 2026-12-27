# Pond Night Terminal für macOS

*The macOS edition of Pond Night Terminal: ASCII animals swimming behind your text in
**Ghostty** (pixel shader), the "Pond Night" colours, a Starship prompt showing your Claude
usage, and a Claude Code status line with 5h/weekly limits. One installer, no admin rights,
everything adjustable with `animals set ...`. Documentation below is in German.*

Die Mac-Version des Setups aus dem [Hauptordner](../README.md), für **Ghostty + zsh + Claude Code**:

- **ASCII-Tiere im Hintergrund** – dieselben sieben Tiere (Koi, Quallen, Schmetterlinge,
  Libellen, Frösche, Kraniche, Krabben), derselbe Shader, nach GLSL portiert. Sie weichen dem
  Text aus, wechseln alle 15 Minuten und pausieren von selbst auf Akku, wenn kein
  Terminal-Fenster zu sehen ist oder eine Vollbild-App vorn liegt.
- **Farben „Pond Night“** – dasselbe Farbschema, Randabstand und Cursor wie unter Windows.
- **Prompt mit Claude-Verbrauch** – derselbe zweizeilige Starship-Prompt; der Pfeil hat die
  Farbe des Tiers, das gerade schwimmt, und wird rot, wenn ein Befehl fehlschlägt.
- **Statuszeile in Claude Code** – Konto · Modell · Kontext-% · 5h-% · Wochen-% · Ordner.
- **Benachrichtigungen** – macOS-Mitteilung mit Ton, wenn Claude fertig ist oder eine
  Rückfrage hat (nur wenn du gerade nicht aufs Terminal schaust), und einmal, wenn ein Limit
  fast erreicht ist.
- **Komfort-Tools** – `z`, Ctrl+R, Ctrl+T, `ll`/`la`/`lt`, `bat`, graue Befehlsvorschläge aus
  dem Verlauf und farbige Befehlszeile.
- **Alles einstellbar** – dieselben Einstellungen und derselbe Befehl: `animals set <name> <wert>`.

```
╭─ ~/projekte/app  main ~2 ?1                      ✻ 5h 7% ↻ 21:30 · wk 81% ↻ Di 08:00   17:58
╰─❯
```

## Was anders ist als unter Windows

| | Windows | macOS |
|---|---|---|
| Terminal | Windows Terminal | **Ghostty** (der einzige verbreitete Mac-Terminal mit Pixel-Shadern; Terminal.app und iTerm2 können das nicht) |
| Shell | PowerShell | **zsh** (Standard-Shell von macOS) |
| Paketmanager | scoop | Homebrew |
| Hintergrundaufgabe | Aufgabenplanung + `TaTick.exe` | launchd + `animals tick` |
| Steuerprogramm | PowerShell + C#-Helfer + Node-Skripte | **ein** Swift-Programm `animals` (Befehle, Hintergrund-Check, Statuszeile, Benachrichtigungen) – Node.js wird nicht gebraucht |
| ASCII-Zeichen des Shaders | Bilddatei `glyphs.png` | als Bitmaps im Shader (`glyphs.glsl`), weil Ghostty einem Shader keine eigene Textur gibt |
| Schrift | Cascadia Code NF wird installiert | keine nötig: Ghostty bringt JetBrains Mono und die Prompt-Symbole schon mit |
| `motion smooth` | zeichnet immer | zeichnet nur, solange das Ghostty-Fenster den Fokus hat |

## Voraussetzungen

| Was | Wozu | Woher |
|---|---|---|
| macOS 13 oder neuer | – | – |
| **Ghostty** 1.4 oder neuer (damit getestet) | Tiere, Farben | `brew install --cask ghostty` oder https://ghostty.org – der Installer bietet es an |
| Apples Befehlszeilenwerkzeuge | bauen das Programm `animals` auf deinem Mac | `xcode-select --install` (wer Homebrew hat, hat sie schon) |
| Homebrew (empfohlen) | lädt die Programme unten | https://brew.sh |
| Claude Code (optional) | Statuszeile, Verbrauch, Benachrichtigungen | https://claude.com/claude-code |

Der Installer holt über Homebrew: `starship`, `zoxide`, `fzf`, `eza`, `bat` und die zwei
zsh-Erweiterungen `zsh-autosuggestions` und `zsh-syntax-highlighting`.

**Intel-Macs:** Homebrew liefert für Intel keine fertigen Pakete mehr und würde die Tools aus
dem Quelltext bauen (das kann Stunden dauern). Der Installer lässt das deshalb bleiben: er holt
dort nur `starship` (fertig, von starship.rs, nach `~/.local/bin`) und die zsh-Erweiterungen.
`zoxide`, `fzf`, `eza` und `bat` sind optional – das Setup läuft ohne sie, es fehlen dann nur
die jeweiligen Komfort-Befehle.

Die Verbrauchsanzeige funktioniert nur mit einem Claude-Abo (Pro/Max): nur dort liefert
Claude Code die Zahlen.

## Installation

1. Repository herunterladen (**Code → Download ZIP**, komplett entpacken) oder
   `git clone https://github.com/Raffir2/pond-night-terminal`.
2. Im Ordner `mac` Doppelklick auf **`install.command`** – oder im Terminal:
   ```
   cd pond-night-terminal/mac
   ./install.sh
   ```
   Falls macOS den Doppelklick blockiert („nicht verifizierter Entwickler“): Rechtsklick →
   *Öffnen*, oder den Terminal-Weg nehmen.
3. Rückfragen mit Enter bestätigen. Das Bauen von `animals` dauert etwa eine halbe Minute.
4. Ghostty öffnen (läuft es schon: mit Cmd+Q **komplett beenden** und neu öffnen). Claude Code
   neu starten.

macOS meldet beim ersten Mal „`animals` kann im Hintergrund ausgeführt werden“ – das ist die
Hintergrundaufgabe für Tierwechsel und Pausen.

Der Installer kann beliebig oft erneut laufen; deine Einstellungen (`config.json`) bleiben.

```
./install.sh --no-tools      keine Programme installieren
./install.sh --no-claude     Claude-Code-Teil auslassen
./install.sh --no-notify     nur die Benachrichtigungen auslassen
./install.sh --no-look       Farben / Randabstand / Cursor von Ghostty nicht anfassen
./install.sh --keep-shell    Ghostty nicht auf zsh stellen (nur relevant, wenn deine Login-Shell eine andere ist)
./install.sh --yes           ohne Rückfragen
./install.sh --dir ~/pond    anderer Zielordner
```

## Was der Installer ändert

Nichts davon braucht Adminrechte, alles betrifft nur dein Benutzerkonto, und von jeder
geänderten Datei liegt vorher eine Kopie in `~/terminal-animals/backups/`.

| Ort | Änderung |
|---|---|
| `~/terminal-animals/` | alle Dateien dieses Setups, das gebaute Programm `animals`, deine Einstellungen |
| Ghostty-Config (`~/.config/ghostty/config.ghostty`) | **eine** Zeile: `config-file = ?~/terminal-animals/ghostty.conf`. Farben, Randabstand, Cursor und der Shader stehen in dieser eigenen Datei – deine Config wird nie umgeschrieben |
| `~/.zshrc` | **eine** Zeile, die `shell.zsh` lädt |
| `~/Library/LaunchAgents/com.pondnight.animals.plist` | startet jede Minute `animals tick` (ein paar Millisekunden, wenn nichts zu tun ist) |
| `~/.claude/settings.json` | `statusLine` und je ein Hook bei `Stop` und `Notification`; vorhandene Hooks bleiben erhalten. Eine vorhandene Statuszeile wird ersetzt (sie steht in der Sicherungskopie) – wer seine behalten will: `--no-claude`. Die Datei wird dabei neu formatiert (Schlüssel alphabetisch). |

Ist deine Login-Shell nicht zsh (z. B. noch bash), stellt das Setup **nur Ghostty** auf zsh
(`command = /bin/zsh`); deine Login-Shell bleibt, wie sie ist. Prompt und Tools werden nur in
Ghostty aktiv, nicht in Terminal.app (dort fehlen die Symbole der Schrift); `POND_EVERYWHERE=1`
in der `~/.zshrc` vor der Setup-Zeile schaltet sie überall ein. Dein eigenes
`~/.config/starship.toml` wird nicht angefasst.

## Bedienung

Alle Befehle und Einstellungen sind dieselben wie unter Windows – siehe
[Haupt-README, Abschnitt „Bedienung“](../README.md#bedienung). Kurzfassung:

```
animals                 Status
animals off / on        aus / an   (aus = kein Shader, keine Hintergrundaufgabe: null Kosten)
animals rotate          regelmäßig ein anderes Tier (Standard)
animals koi             bei einem bleiben: butterfly koi jellyfish dragonfly frog crane crab
animals next            jetzt zum nächsten
animals snooze 30       30 Minuten ausblenden
animals config          alle Einstellungen
animals set <name> <wert>       ändern, z. B.  animals set motion eco
animals preset <name>   fertige Bündel: calm, lively, faint, saver
animals doctor          prüft alle Teile des Setups und nennt zu jedem Problem die Abhilfe
animals update          neueste Version von GitHub holen (Einstellungen bleiben)
```

Die Tab-Taste vervollständigt Befehle, Einstellungsnamen und Werte. Änderungen wirken sofort:
`animals` schreibt `ghostty.conf` neu und lässt Ghostty seine Config neu laden.

Unterschiede bei den Einstellungen:

| Name | Standard | Bedeutung auf dem Mac |
|---|---|---|
| `motion` | smooth | `smooth` = flüssig, jedes Bild neu, **solange Ghostty den Fokus hat**; `eco` = bewegt sich, wenn das Terminal ohnehin neu zeichnet (Cursor-Blinken, Tippen, Ausgabe); `still` = Standbild |
| `scale` | auto | *(nur Mac)* Bildschirm-Pixel pro Punkt, bestimmt die Größe der Tiere: `auto` = wie der Hauptbildschirm, `2` = Retina, `1` = externer Monitor ohne Retina |
| `gamemode` | on | pausieren, solange eine andere App einen ganzen Bildschirm bedeckt (und kein Terminal auf einem zweiten Bildschirm zu sehen ist) |
| `pause-hidden` | on | pausieren, solange kein Ghostty-Fenster zu sehen ist (minimiert, ausgeblendet, anderer Schreibtisch) |
| `still-below` | 20 | *(nur Mac)* unter diesem Akkustand (in %, auch beim Laden) laufen keine Animationen: statt des Shaders steht ein ruhiges Koi-Bild im Hintergrund. Ab dem Wert schwimmen die Tiere wieder; `0` = nie |
| `language` | auto | `auto` = wie macOS |

Tastatur: Ctrl+R (Verlauf), Ctrl+T (Dateien suchen), → übernimmt den grauen Vorschlag.
„In Unterordner wechseln“ liegt auf Alt+C; auf deutschen Tastaturen ist die Wahltaste für
Sonderzeichen belegt, dort stattdessen **Esc, dann c**.

### Eigene Ergänzungen

Ein erneuter Lauf des Installers oder `animals update` überschreibt die Dateien in
`~/terminal-animals` (außer `config.json`). Für Eigenes, das Updates überlebt, gibt es
`local.zsh` (neben `shell.zsh`): die Datei wird nie mitgeliefert und nie überschrieben und in
jedem Ghostty-Fenster geladen – eigene Aliase, Funktionen, Farben. Definiert sie eine Funktion
`pond_local_usage`, kann der Prompt Verbrauchszahlen aus einer weiteren Quelle zeigen (siehe
Ende von `shell.zsh`). Das Gegenstück zu `claude\local.mjs` der Windows-Version gibt es auf
dem Mac nicht, weil die Statuszeile hier kein Skript, sondern Teil des Programms `animals` ist.

## Was es kostet

Gemessen auf einem MacBook Pro 16″ von 2019 (Intel-Grafik UHD 630, Retina), Ghostty-Fenster
120 × 34 Zeichen, Auslastung der Intel-Grafik. Die Grundlast des Rechners lag während der
Messung bei 38 % (animiertes Hintergrundbild). Auf Apple-Silicon-Macs wurde nicht gemessen; bei
größeren Fenstern steigt die Last.

| Zustand des Fensters | Tiere aus | `still` / `eco` | `smooth` |
|---|---|---|---|
| ruhig (nur der Cursor blinkt) | 34–38 % | 38–41 % | 94–98 % |
| zeichnet 10-mal pro Sekunde neu (Ausgabe läuft, Claude arbeitet) | 38 % | 51–73 % je nach Tier | 96 % |

Was das heißt:

- Die Kosten entstehen **pro neu gezeichnetem Bild**. `eco` und `still` zeichnen kein einziges
  Bild extra, rechnen die Tiere aber bei jedem Bild mit, das das Terminal ohnehin zeichnet. Ein
  ruhiges Fenster kostet deshalb fast nichts, eines mit laufender Ausgabe spürbar.
- Die Tiere sind verschieden teuer (bei 10 Bildern pro Sekunde, über der Grundlast):
  Schmetterling und Kranich +13, Qualle und Libelle +17, Krabbe +18, Frosch +20, **Koi +34**
  Prozentpunkte. Halbe `density` senkt den Koi auf +22.
- Seit 1.3.0 rechnet der Shader weniger (die Tabelle und die Werte oben sind älter). GPU-Zeit pro
  Sekunde in einem Fenster, in dem Claude arbeitet, über der Grundlast ohne Hintergrund: Koi
  451 → 267 ms, Frosch 320 → 245 ms, Krabbe 278 → 212 ms. Das Standbild bei wenig Akku: rund 15 ms.
- `smooth` lastet diese Grafik immer aus: schon das bloße Neuzeichnen in voller Bildrate ohne
  Tiere kostet hier 67–70 %. Auf älteren Intel-MacBooks also **`animals set motion eco`**; wer
  es noch leichter will: `animals set density 0.35` oder die Koi aus der Rotation nehmen
  (`animals set rotation butterfly jellyfish dragonfly frog crane crab`).
- Anders als unter Windows kostet `smooth` nichts, solange Ghostty nicht im Vordergrund ist.

| Teil | Kosten |
|---|---|
| Tiere pausiert / aus | nichts – der Shader ist dann ganz abgeschaltet |
| Standbild bei wenig Akku (`still-below`) | kein Shader; Ghostty zeichnet ein fertiges Bild als Textur |
| Hintergrundaufgabe | einmal pro Minute und beim Anmelden `animals tick`, wenige Millisekunden; solange pausiert ist, schaut sie alle zwei Sekunden nach, ob der Grund noch besteht (bei wenig Akku nur einmal pro Minute). Bei `animals off` ist sie entladen. |
| Prompt | ein Start von `starship` pro Eingabezeile; die Verbrauchszahlen liest zsh selbst aus zwei kleinen Dateien, ohne ein Programm zu starten |
| Statuszeile | ein Start von `animals statusline` pro Aktualisierung (etwa 60 ms auf dem Intel-MacBook) |

## Wenn etwas nicht stimmt

Erster Schritt: **`animals doctor`**.

**Keine Tiere** – `animals` zeigt den Status und, falls pausiert, den Grund. Steht ein ruhiges Koi-Bild da, ist der Akku unter 20 % (`animals set still-below 0` schaltet das ab). Auf Akku wird
pausiert (`animals set pause-battery off`). Ghostty muss Version 1.4 oder neuer sein. Lädt der
Shader nicht, steht der Grund in Ghosttys Log:
`log show --last 1m --predicate 'process == "ghostty"' | grep -i shader`.

**Die Tiere sind zu groß oder zu klein** – auf einem externen Monitor ohne Retina:
`animals set scale 1` (bzw. `2`).

**Der Prompt sieht aus wie vorher** – ein neues Ghostty-Fenster öffnen. `starship` muss
installiert sein (`animals doctor`). In anderen Terminals bleibt der Prompt absichtlich aus.

**Kein Verbrauch im Prompt / in der Statuszeile** – Claude Code neu starten und eine Nachricht
senden. Mit `--no-claude` installiert (oder eigene Statuszeile behalten)? Dann gibt es keine
Zahlen; nachholen mit `animals claude-settings install`.

**Keine Benachrichtigungen** – sie kommen absichtlich nicht, wenn das Terminal vorn ist und du
in der letzten Minute aktiv warst. Sonst in den *Systemeinstellungen → Mitteilungen* prüfen,
dass „Skripteditor“ Mitteilungen zeigen darf (macOS zeigt Mitteilungen von Skripten unter
diesem Namen) und kein Fokus-Modus aktiv ist.

**Der Bau schlägt fehl** – die Meldungen stehen in `~/terminal-animals/build.log`;
`xcode-select --install` aktualisiert die Werkzeuge.

## Entfernen

Doppelklick auf **`uninstall.command`** (oder `./uninstall.sh`). Das nimmt die
Hintergrundaufgabe, die Zeile in der Ghostty-Config, die Zeile in `~/.zshrc` und die
Claude-Code-Einträge wieder heraus. Danach kann `~/terminal-animals` gelöscht werden.

## Was im Paket steckt

```
install.command / install.sh       Installer
uninstall.command / uninstall.sh   Deinstaller
files/
  animals-core.glsl       der Shader (alle 7 Tiere), GLSL-Zwilling von animals-core.hlsl
  glyphs.glsl             die ASCII-Zeichen als Bitmaps
  koi-still.png           das Standbild für wenig Akku (Quelle: ../tools/koi-still.glsl)
  make_glyphs.swift       erzeugt glyphs.glsl neu (nur nötig, wenn du Zeichen änderst)
  shell.zsh               wird von ~/.zshrc geladen: Befehl `animals`, Prompt, Tools, Tab-Vervollständigung
  starship.toml           Aufbau und Farben des Prompts
  src/*.swift             Quelltext des Programms `animals` (wird bei der Installation gebaut)
    main.swift            Einstieg, Verteilung der Befehle
    Commands.swift        Status, Wechsel, Einstellungen, der minütliche Check
    Settings.swift        Einstellungen und Zustand (config.json, state.json)
    Ghostty.swift         ghostty.conf, Shader-Datei, Neuladen
    System.swift          Leerlauf, Akku, Fenster; die launchd-Aufgabe
    Claude.swift          Statuszeile, Benachrichtigungen, Einträge in Claudes settings.json
    Setup.swift           install / uninstall / update
    Doctor.swift          `animals doctor`
    Support.swift         Dateien, JSON, Programme starten
  VERSION                 Versionsnummer (für `animals update`)
  LICENSE-ascii-animals   Lizenz der Vorlage
```

Es wird kein fertiges Programm mitgeliefert und keine Zugangsdaten angefasst: `animals` wird
aus dem offen lesbaren Swift-Quelltext auf deinem Mac gebaut. Um zu erkennen, ob ein
Terminal-Fenster zu sehen ist, liest es nur App-Namen und Fensterpositionen (keine Inhalte,
keine Bildschirmaufnahme-Berechtigung nötig).

Lizenz und Dank: wie im [Hauptordner](../README.md#dank-und-lizenz) (MIT; die Tiere sind eine
Portierung von ascii-animals).
