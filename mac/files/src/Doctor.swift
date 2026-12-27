// `animals doctor`: is every part of the setup where it should be?
import Foundation

func doctor(_ state: State, _ config: Config) {
    var problems = 0
    func ok(_ text: String) { print("  ok  \(text)") }
    func note(_ text: String) { print("  --  \(text)") }
    func bad(_ text: String, _ fix: String) { problems += 1; print("  !!  \(text)"); if !fix.isEmpty { print("      -> \(fix)") } }

    print("Pond Night Terminal \(version) in \(Paths.root.path)")
    print("Ghostty")
    if Ghostty.cli == nil { bad("Ghostty is not installed", "brew install --cask ghostty   (or https://ghostty.org)") }
    else if let v = Ghostty.version {
        if Setup.newer("1.4.0", than: v) { bad("version \(v): the animals are made for Ghostty 1.4 or newer", "brew upgrade --cask ghostty") } else { ok("version \(v)") }
    }
    if Ghostty.hasInclude() { ok("config loads this setup: \(Ghostty.userConfig.path)") }
    else { bad("Ghostty's config does not load this setup (\(Ghostty.userConfig.path))", "animals install") }
    let conf = readText(Paths.ghosttyConf) ?? ""
    let shader = conf.components(separatedBy: "\n").first { $0.hasPrefix("custom-shader = ") }.map { String($0.dropFirst("custom-shader = ".count)) }
    if !state.enabled { note("animals are off (animals on)") }
    else if state.backdrop == .picture {
        if exists(Paths.stillPicture) { ok("battery below \(config.shown("still-below")) %: still picture instead of the animals") }
        else { bad("the still picture is missing: \(Paths.stillPicture.path)", "run the installer again") }
    }
    else if state.autoPaused { note("animals are paused right now (\(state.pauseReason))") }
    else if let file = shader {
        if FileManager.default.fileExists(atPath: file) { ok("shader: \(URL(fileURLWithPath: file).lastPathComponent) (\(animalNames[state.animal]), motion \(config.text("motion")), scale \(number(Shader.scale(config))))") }
        else { bad("the shader file is missing: \(file)", "animals on") }
    } else { bad("no shader is set although the animals are on", "animals on") }
    for name in ["animals-core.glsl", "glyphs.glsl"] where !exists(Paths.root.appendingPathComponent(name)) {
        bad("\(name) is missing in \(Paths.root.path)", "run the installer again")
    }
    if InstallOptions.load().noLook { note("look (colours, padding) left as it was (installed with --no-look)") } else { ok("look: Pond Night") }
    if Ghostty.pids.isEmpty { note("Ghostty is not running right now") }

    print("Background task")
    if !Task.installed { bad("task \(Task.label) does not exist: no rotation, no automatic pauses", "animals install") }
    else if Task.loaded { ok("animals tick every minute") }
    else if Task.needed(state, config) { bad("the task should be running but is not loaded", "animals on") }
    else { ok("resting (nothing to watch right now)") }

    print("Shell (zsh)")
    if Setup.shellLineInstalled() { ok("\(Setup.zshrc.path) loads the setup") } else { bad("\(Setup.zshrc.path) does not load the setup", "animals install") }
    if !Ghostty.loginShellIsZsh {
        if InstallOptions.load().keepShell { note("your login shell is not zsh and Ghostty keeps it (--keep-shell): prompt and tools only show in zsh") }
        else { ok("Ghostty starts zsh (your login shell stays as it is)") }
    }
    if which("starship") != nil { ok("starship found") } else { bad("starship is not installed: no prompt", "brew install starship   (or: curl -sS https://starship.rs/install.sh | sh)") }
    let missing = ["git", "zoxide", "fzf", "eza", "bat"].filter { which($0) == nil }
    if missing.isEmpty { ok("git, zoxide, fzf, eza, bat found") } else { note("optional tools not installed: \(missing.joined(separator: ", ")) (brew install \(missing.joined(separator: " ")))") }

    print("Claude Code")
    let settingsFile = Paths.claudeDir.appendingPathComponent("settings.json")
    let merge = "animals claude-settings install"
    if !exists(settingsFile) { note("no Claude Code settings found (optional part; later: \(merge))") }
    else if let settings = readJson(settingsFile) {
        if Claude.isOurs((settings["statusLine"] as? [String: Any])?["command"], "statusline") { ok("status line is set") }
        else { note("the status line is not this setup's, so the prompt gets no usage numbers (to use it: \(merge))") }
        let stops = (settings["hooks"] as? [String: Any])?["Stop"] as? [[String: Any]] ?? []
        let hooked = stops.contains { ($0["hooks"] as? [[String: Any]] ?? []).contains { Claude.isOurs($0["command"], "notify") } }
        if hooked { ok("notifications are set (notify: \(config.text("notify")))") } else { note("notification hooks are not set (fine if you chose that; otherwise: \(merge))") }
        if let changed = (try? FileManager.default.attributesOfItem(atPath: Paths.usageLive.path))?[.modificationDate] as? Date {
            note("usage numbers last updated \(Int(-changed.timeIntervalSinceNow / 60)) min ago")
        } else { note("no usage numbers yet (they appear after the first reply in Claude Code, Claude subscriptions only)") }
    } else { bad("\(settingsFile.path) is not valid JSON", "") }

    if let log = readText(Paths.log) {
        print("Last errors (\(Paths.log.path))")
        log.split(separator: "\n").suffix(3).forEach { print("      \($0)") }
    }
    print("")
    print(problems > 0 ? "\(problems) problem(s) found, see the lines marked !!" : "all good.")
}
