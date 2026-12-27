// The `animals` commands: status, switching, settings, the minute-by-minute housekeeping.
import Foundation

let helpText = """
  animals: control the ASCII animal background in Ghostty and the settings of this setup.

    animals                 status
    animals on | off        show / hide them (off = no shader, no background task: zero cost)
    animals rotate          a different animal every 15 minutes (default)
    animals koi             stay on one: butterfly koi jellyfish dragonfly frog crane crab
    animals next            switch to the next one now
    animals snooze 30       hide them for 30 minutes (animals snooze off = back now)
    animals config          list all settings with their values
    animals set <name> <value>     change a setting, e.g.  animals set motion eco
    animals reset [<name>]  one setting (or all) back to default
    animals preset <name>   a bundle of settings: calm, lively, faint, saver
    animals doctor          check that every part of the setup is in place
    animals version | update       show the version / get the newest one from GitHub
    animals install         set up (Ghostty config line, background task, shell line)
    animals uninstall       remove all of it again
    all settings: animals config
"""

let pauseWords = ["game": "game / fullscreen app in front", "hidden": "no terminal window on screen",
                  "battery": "on battery", lowBatteryReason: "battery low, still koi picture", "idle": "you are away"]

func statusLines(_ state: State, _ config: Config) -> [String] {
    let mode = !state.enabled ? "off" : state.mode == "rotate" ? "rotating every \(config.shown("rotate-minutes")) min" : "fixed"
    let why = state.pauseReason == "snooze" ? "snoozed until \(clock(Date(timeIntervalSince1970: state.snoozeUntil)))" : pauseWords[state.pauseReason] ?? state.pauseReason
    let paused = state.enabled && state.autoPaused ? " (paused: \(why))" : ""
    let hint = config.text("motion") == "smooth" ? " (redrawn every frame while Ghostty is in front; \"animals set motion eco\" costs next to nothing)" : ""
    let idle = config.num("pause-idle") > 0 ? "\(config.shown("pause-idle")) min" : "off"
    let still = config.num("still-below") > 0 ? "below \(config.shown("still-below")) % battery" : "off"
    let task = !Task.installed ? "not installed" : Task.loaded ? "running" : "resting (nothing to watch)"
    return [
        "animals: \(mode), now showing \(animalNames[state.animal])\(paused)",
        "  motion: \(config.text("motion"))\(hint)",
        "  pauses: fullscreen apps \(config.shown("gamemode")) | hidden \(config.shown("pause-hidden")) | battery \(config.shown("pause-battery")) | idle \(idle)",
        "  still picture: \(still)",
        "  background task: \(task)",
        "  commands: on | off | rotate | next | snooze <min> | config | set <name> <value> | reset [<name>] | preset <name> | doctor | update | help",
        "  animals:  \(animalNames.joined(separator: " | "))",
    ]
}

func nextAnimal(_ state: State, _ config: Config) -> Int {
    let pool = config.list("rotation").compactMap { animalNames.firstIndex(of: $0) }
    guard !pool.isEmpty else { return state.animal }
    if config.text("rotation-order") == "random", let pick = pool.filter({ $0 != state.animal }).randomElement() { return pick }
    let at = pool.firstIndex(of: state.animal) ?? -1
    return pool[(at + 1) % pool.count]
}

/// The prompt's layout file: starship.toml as shipped, or, while a prompt setting differs from
/// its default, a generated copy of it with the parts you switched off taken out.
func updatePromptConfig(_ config: Config) {
    let git = config.text("prompt-git"), time = config.bool("prompt-time")
    if git == "full" && time { try? FileManager.default.removeItem(at: Paths.starshipUserToml); return }
    guard let shipped = readText(Paths.starshipToml) else { return }
    func without(_ text: String, _ pattern: String, _ with: String = "") -> String {
        text.replacingOccurrences(of: pattern, with: with, options: .regularExpression)
    }
    let noStatus = git != "full" ? without(shipped, #"(?m)^\$git_status\\\n"#) : shipped
    // without any git part starship does not even have to look for a repository
    let noGit = git == "off"
        ? without(noStatus, #"(?m)^\$git_(branch|state)\\\n"#).replacingOccurrences(of: "truncate_to_repo = true", with: "truncate_to_repo = false")
        : noStatus
    let noTime = time ? noGit : without(noGit, #"\\\n\$time\n"#, "\n")
    let note = "# Generated from starship.toml by \"animals set prompt-git / prompt-time\". Edit starship.toml, not this file.\n"
    try? writeText(Paths.starshipUserToml, note + noTime)
}

/// One round of housekeeping: pause / resume, then rotate when due. `watch`: while paused,
/// keep looking (every 2 s, for under a minute) so the animals are back soon after you are.
func tick(_ state: State, _ config: Config, watch: Bool) throws -> State {
    guard state.enabled else { return state }
    var reason = pauseReason(state, config)
    // a battery fills slowly: the next round in a minute is soon enough, no need to keep looking
    if watch && state.autoPaused {
        let end = now() + 52
        while !reason.isEmpty && reason != lowBatteryReason && now() < end { Thread.sleep(forTimeInterval: 2); reason = pauseReason(state, config) }
    }
    if !reason.isEmpty && !state.autoPaused {
        return try saved(try apply(state.with { $0.autoPaused = true; $0.pauseReason = reason }, config), config)
    }
    if reason.isEmpty && state.autoPaused {
        return try saved(try apply(state.with { $0.autoPaused = false; $0.pauseReason = ""; $0.snoozeUntil = 0 }, config), config)
    }
    if state.autoPaused {   // e.g. the snooze ended while the window was hidden
        if state.pauseReason == reason { return state }
        let changed = state.with { $0.pauseReason = reason }
        return try saved(changed.backdrop == state.backdrop ? changed : try apply(changed, config), config)
    }
    // rotation: when due, but never while you are typing
    guard state.mode == "rotate", now() - state.lastSwitch >= config.num("rotate-minutes") * 60 - 30, Probe.idleSeconds() >= 30 else { return state }
    let next = nextAnimal(state, config)
    if next == state.animal { return try saved(state.with { $0.lastSwitch = now().rounded() }, config) }
    return try saved(try apply(state.with { $0.animal = next }, config), config)
}

@discardableResult
func saved(_ state: State, _ config: Config) throws -> State {
    try state.save()
    writeShellState(state, config)
    return state
}

/// Show the animals again as chosen (clears pauses; a low battery still means the picture), apply, save, report.
func switchTo(_ state: State, _ config: Config, _ change: (inout State) -> Void) throws {
    let wanted = state.with { $0.enabled = true; $0.autoPaused = false; $0.pauseReason = ""; $0.snoozeUntil = 0; change(&$0) }
    let done = try saved(try apply(wanted, config), config)
    Task.sync(done, config)
    statusLines(done, config).forEach { print($0) }
}

func afterSettingsChange(_ state: State, _ config: Config, effects: Set<Effect>) throws {
    writeShellState(state, config)
    let shown = effects.contains(.shader) && state.showing ? try saved(try apply(state, config), config) : state
    if effects.contains(.prompt) { updatePromptConfig(config) }
    if effects.contains(.watch) {
        let ticked = try tick(shown, config, watch: false)
        Task.sync(ticked, config)
    }
}

extension Effect: Hashable {}

func commandSet(_ state: State, _ config: Config, name: String, value: String) throws {
    guard !name.isEmpty else { config.listing.forEach { print($0) }; return }
    guard let d = def(named: name) else { print("animals: no setting '\(name)'."); config.listing.forEach { print($0) }; return }
    let changed = config.with(name, try parseSetting(d, value))
    try changed.save()
    print("\(name): \(changed.shown(name))")
    try afterSettingsChange(state, changed, effects: [d.effect])
}

func commandReset(_ state: State, _ config: Config, name: String) throws {
    if !name.isEmpty && def(named: name) == nil { print("animals: no setting '\(name)'."); return }
    let changed = defs.filter { name.isEmpty || $0.name == name }.reduce(config) { $0.with($1.name, $1.def) }
    try changed.save()
    try afterSettingsChange(state, changed, effects: [.shader, .prompt, .watch])
    changed.listing.forEach { print($0) }
}

func commandPreset(_ state: State, _ config: Config, name: String) throws {
    guard let preset = presets.first(where: { $0.name == name }) else {
        print("presets (animals preset <name>):")
        for p in presets {
            let shown = p.values.map { "\($0.0) \(Config(values: [$0.0: $0.1]).shown($0.0))" }.joined(separator: ", ")
            print("  \(pad(p.name, 8)) \(shown)")
        }
        print("  back to the defaults: animals reset")
        return
    }
    let changed = preset.values.reduce(config) { $0.with($1.0, $1.1) }
    try changed.save()
    preset.values.forEach { print("\($0.0): \(changed.shown($0.0))") }
    try afterSettingsChange(state, changed, effects: [.shader, .watch])
}

func commandSnooze(_ state: State, _ config: Config, argument: String) throws {
    if ["off", "stop", "0"].contains(argument) {
        let back = try tick(try saved(state.with { $0.snoozeUntil = 0 }, config), config, watch: false)
        Task.sync(back, config)
        statusLines(back, config).forEach { print($0) }
        return
    }
    let minutes = argument.isEmpty ? 30 : Double(argument.replacingOccurrences(of: ",", with: "."))
    guard let min = minutes else { print("animals: snooze <minutes> (or: snooze off)"); return }
    guard min >= 1 && min <= 1440 else { print("animals: snooze takes 1 to 1440 minutes"); return }
    guard state.enabled else { print("animals: they are off already."); return }
    let until = now() + (min * 60).rounded()
    let snoozed = try tick(try saved(state.with { $0.snoozeUntil = until }, config), config, watch: false)
    Task.sync(snoozed, config)
    print("animals: hidden until \(clock(Date(timeIntervalSince1970: until))). 'animals snooze off' or 'animals on' brings them back sooner.")
}
