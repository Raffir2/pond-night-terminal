// Your settings (config.json: only what differs from the defaults) and the animals' state (state.json).
import Foundation

let animalNames = ["butterfly", "koi", "jellyfish", "dragonfly", "frog", "crane", "crab"]
let statusParts = ["account", "model", "context", "5h", "week", "folder"]

enum Value: Equatable {
    case num(Double), bool(Bool), text(String), list([String])

    var json: Any {
        switch self {
        case .num(let x): return x == x.rounded() ? Int(x) as Any : x as Any
        case .bool(let b): return b
        case .text(let s): return s
        case .list(let items): return items
        }
    }
}

enum Kind {
    case num(min: Double, max: Double)
    case bool
    case choice([String])
    case list([String])
}

enum Effect { case none, shader, prompt, watch }   // what has to be refreshed when the setting changes

struct Def {
    let name: String      // on the command line
    let key: String       // in config.json (the same keys as the Windows version)
    let kind: Kind
    let def: Value
    let effect: Effect
    let help: String
}

let defs: [Def] = [
    Def(name: "intensity", key: "intensity", kind: .num(min: 0, max: 1), def: .num(0.62), effect: .shader, help: "how strongly the animals show through (0-1)"),
    Def(name: "density", key: "density", kind: .num(min: 0.1, max: 3), def: .num(0.7), effect: .shader, help: "how many animals (1 = as in the original)"),
    Def(name: "speed", key: "speed", kind: .num(min: 0.1, max: 3), def: .num(1), effect: .shader, help: "how fast they move"),
    Def(name: "text-halo", key: "textHalo", kind: .num(min: 0, max: 1), def: .num(0.9), effect: .shader, help: "how much they fade next to text (0-1)"),
    Def(name: "motion", key: "motion", kind: .choice(["smooth", "eco", "still"]), def: .text("smooth"), effect: .shader, help: "smooth = every frame while focused (GPU load), eco = with the terminal's own repaints (near free), still = frozen"),
    Def(name: "scale", key: "scale", kind: .choice(["auto", "1", "2"]), def: .text("auto"), effect: .shader, help: "screen pixels per point: auto = like the main display, 2 = Retina, 1 = other screens"),
    Def(name: "rotation", key: "rotation", kind: .list(animalNames), def: .list(animalNames), effect: .watch, help: "animals that take part in the rotation (or: all)"),
    Def(name: "rotation-order", key: "rotationOrder", kind: .choice(["sequence", "random"]), def: .text("sequence"), effect: .none, help: "next animal: in sequence or at random"),
    Def(name: "rotate-minutes", key: "rotateMinutes", kind: .num(min: 1, max: 1440), def: .num(15), effect: .watch, help: "minutes between two animals"),
    Def(name: "gamemode", key: "gamemode", kind: .bool, def: .bool(true), effect: .watch, help: "pause while a game / fullscreen app is in front"),
    Def(name: "pause-hidden", key: "pauseHidden", kind: .bool, def: .bool(true), effect: .watch, help: "pause while no terminal window is on screen"),
    Def(name: "pause-battery", key: "pauseBattery", kind: .bool, def: .bool(true), effect: .watch, help: "pause while the Mac runs on battery"),
    Def(name: "still-below", key: "stillBelow", kind: .num(min: 0, max: 100), def: .num(20), effect: .watch, help: "below this battery percentage: a still koi picture instead of the animals (0 = never)"),
    Def(name: "pause-idle", key: "pauseIdle", kind: .num(min: 0, max: 1440), def: .num(0), effect: .watch, help: "pause after this many minutes without input (0 = never)"),
    Def(name: "prompt-git", key: "promptGit", kind: .choice(["full", "branch", "off"]), def: .text("full"), effect: .prompt, help: "git in the prompt: full = branch + status, branch = faster, off = fastest"),
    Def(name: "prompt-time", key: "promptTime", kind: .bool, def: .bool(true), effect: .prompt, help: "show the clock in the prompt"),
    Def(name: "usage-prompt", key: "usagePrompt", kind: .bool, def: .bool(true), effect: .none, help: "show Claude usage in the prompt"),
    Def(name: "warn", key: "warn", kind: .num(min: 1, max: 100), def: .num(60), effect: .none, help: "usage percent from which numbers turn yellow"),
    Def(name: "hot", key: "hot", kind: .num(min: 1, max: 100), def: .num(85), effect: .none, help: "usage percent from which numbers turn red"),
    Def(name: "statusline", key: "statusline", kind: .list(statusParts), def: .list(statusParts), effect: .none, help: "parts of the Claude Code status line, in this order"),
    Def(name: "notify", key: "notify", kind: .choice(["all", "ask", "off"]), def: .text("all"), effect: .none, help: "notifications: all = done + questions, ask = questions only, off"),
    Def(name: "notify-sound", key: "notifySound", kind: .bool, def: .bool(true), effect: .none, help: "play a sound with notifications"),
    Def(name: "notify-usage", key: "notifyUsage", kind: .bool, def: .bool(true), effect: .none, help: "notify once when Claude usage crosses the red threshold"),
    Def(name: "language", key: "language", kind: .choice(["auto", "de", "en"]), def: .text("auto"), effect: .none, help: "language of notifications (auto = like macOS)"),
]

func def(named name: String) -> Def? { defs.first { $0.name == name } }

/// All settings by name; anything missing or unusable in config.json falls back to its default.
struct Config {
    let values: [String: Value]

    static func load() -> Config {
        let saved = readJson(Paths.config) ?? [:]
        let pairs = defs.map { d in (d.name, saved[d.key].flatMap { Config.accept($0, for: d) } ?? d.def) }
        return Config(values: Dictionary(uniqueKeysWithValues: pairs))
    }

    /// A hand-edited file may hold anything: keep what fits.
    private static func accept(_ raw: Any, for d: Def) -> Value? {
        switch d.kind {
        case .num(let min, let max):
            guard !(raw is Bool), let x = (raw as? NSNumber)?.doubleValue, x >= min, x <= max else { return nil }
            return .num(x)
        case .bool:
            guard let n = raw as? NSNumber, CFGetTypeID(n) == CFBooleanGetTypeID() else { return nil }
            return .bool(n.boolValue)
        case .choice(let of):
            guard let s = raw as? String, of.contains(s) else { return nil }
            return .text(s)
        case .list(let of):
            guard let items = raw as? [Any] else { return nil }
            let kept = unique(items.compactMap { $0 as? String }.filter { of.contains($0) })
            return kept.isEmpty ? nil : .list(kept)
        }
    }

    func with(_ name: String, _ value: Value) -> Config { Config(values: values.merging([name: value]) { _, new in new }) }

    func save() throws {
        let changed = defs.filter { values[$0.name] != $0.def }
        if changed.isEmpty { try? FileManager.default.removeItem(at: Paths.config); return }
        let object = Dictionary(uniqueKeysWithValues: changed.map { ($0.key, values[$0.name]!.json) })
        try writeText(Paths.config, try jsonText(object) + "\n")
    }

    func isDefault(_ name: String) -> Bool { values[name] == def(named: name)?.def }
    func num(_ name: String) -> Double { if case .num(let x)? = values[name] { return x }; return 0 }
    func bool(_ name: String) -> Bool { if case .bool(let b)? = values[name] { return b }; return false }
    func text(_ name: String) -> String { if case .text(let s)? = values[name] { return s }; return "" }
    func list(_ name: String) -> [String] { if case .list(let l)? = values[name] { return l }; return [] }

    func shown(_ name: String) -> String {
        guard let value = values[name] else { return "" }
        switch value {
        case .bool(let b): return b ? "on" : "off"
        case .num(let x): return number(x)
        case .text(let s): return s
        case .list(let items): return name == "rotation" && isDefault(name) ? "all" : items.joined(separator: ",")
        }
    }

    var listing: [String] {
        let rows = defs.map { "  \(isDefault($0.name) ? " " : "*") \(pad($0.name, 15)) \(pad(shown($0.name), 38)) \($0.help)" }
        return ["settings (animals set <name> <value>, animals reset <name>):"] + rows + ["  (* = changed by you; stored in \(Paths.config.path))"]
    }
}

func unique(_ items: [String]) -> [String] {
    items.reduce(into: [String]()) { kept, item in if !kept.contains(item) { kept.append(item) } }
}

/// Text from the command line -> value; throws a message for the user when it does not fit.
func parseSetting(_ d: Def, _ input: String) throws -> Value {
    let text = input.trimmingCharacters(in: .whitespaces).lowercased()
    switch d.kind {
    case .bool:
        if ["on", "true", "1", "yes", "ja", "an"].contains(text) { return .bool(true) }
        if ["off", "false", "0", "no", "nein", "aus"].contains(text) { return .bool(false) }
        throw Failure("\(d.name): on or off")
    case .num(let min, let max):
        // 0,4 (German decimal comma) arrives as "0,4" or, typed as two words, as "0 4"
        let normal = text.replacingOccurrences(of: #"[,\s]+"#, with: ".", options: .regularExpression)
        guard let x = Double(normal), x >= min, x <= max else { throw Failure("\(d.name): a number from \(number(min)) to \(number(max))") }
        return .num(x)
    case .choice(let of):
        guard of.contains(text) else { throw Failure("\(d.name): one of \(of.joined(separator: ", "))") }
        return .text(text)
    case .list(let of):
        if text == "all" || text.isEmpty { return d.def }
        let items = unique(text.split(whereSeparator: { ",; ".contains($0) }).map(String.init))
        let bad = items.filter { !of.contains($0) }
        guard bad.isEmpty else { throw Failure("\(d.name): unknown '\(bad.joined(separator: ", "))' - choose from \(of.joined(separator: ", "))") }
        return .list(items)
    }
}

/// Bundles of settings for `animals preset <name>`.
let presets: [(name: String, values: [(String, Value)])] = [
    ("calm", [("intensity", .num(0.45)), ("density", .num(0.5)), ("speed", .num(0.7))]),
    ("lively", [("intensity", .num(0.7)), ("density", .num(1.2)), ("speed", .num(1.3))]),
    ("faint", [("intensity", .num(0.3)), ("text-halo", .num(1))]),
    ("saver", [("motion", .text("eco")), ("pause-idle", .num(10))]),
]

struct State: Codable {
    var enabled = true
    var mode = "rotate"          // rotate | fixed
    var animal = 1
    var lastSwitch: Double = 0   // unix seconds
    var slot = "a"               // active-a.glsl / active-b.glsl, alternating
    var autoPaused = false
    var pauseReason = ""
    var snoozeUntil: Double = 0

    init() {}
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        enabled = try c.decodeIfPresent(Bool.self, forKey: .enabled) ?? true
        mode = try c.decodeIfPresent(String.self, forKey: .mode) ?? "rotate"
        animal = min(max(try c.decodeIfPresent(Int.self, forKey: .animal) ?? 1, 0), animalNames.count - 1)
        lastSwitch = try c.decodeIfPresent(Double.self, forKey: .lastSwitch) ?? 0
        slot = try c.decodeIfPresent(String.self, forKey: .slot) ?? "a"
        autoPaused = try c.decodeIfPresent(Bool.self, forKey: .autoPaused) ?? false
        pauseReason = try c.decodeIfPresent(String.self, forKey: .pauseReason) ?? ""
        snoozeUntil = try c.decodeIfPresent(Double.self, forKey: .snoozeUntil) ?? 0
    }

    static func load() -> State {
        guard let data = try? Data(contentsOf: Paths.state), let state = try? JSONDecoder().decode(State.self, from: data) else { return State() }
        return state
    }

    /// A changed copy; the original stays as it is.
    func with(_ change: (inout State) -> Void) -> State { var copy = self; change(&copy); return copy }

    func save() throws {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        try writeText(Paths.state, String(decoding: try encoder.encode(self), as: UTF8.self) + "\n")
    }

    var showing: Bool { enabled && !autoPaused }

    /// What belongs behind the text right now.
    var backdrop: Backdrop {
        if showing { return .animals }
        return enabled && pauseReason == lowBatteryReason ? .picture : .plain
    }
}

enum Backdrop { case animals, picture, plain }

/// Pause reason of `still-below`: the only pause that shows a picture instead of nothing.
let lowBatteryReason = "low-battery"
let koiIndex = 1

/// What the prompt needs, as plain `key=value` lines: shell.zsh reads this without starting a program.
func writeShellState(_ state: State, _ config: Config) {
    let lines = [
        "animal=\(state.enabled && state.backdrop != .picture ? state.animal : koiIndex)",
        "warn=\(number(config.num("warn")))",
        "hot=\(number(config.num("hot")))",
        "usagePrompt=\(config.bool("usage-prompt") ? 1 : 0)",
        "german=\(isGerman(config) ? 1 : 0)",
    ]
    try? writeText(Paths.shellState, lines.joined(separator: "\n") + "\n")
}

/// German or English: `animals set language`, otherwise like macOS.
func isGerman(_ config: Config) -> Bool {
    let choice = config.text("language")
    if choice == "de" || choice == "en" { return choice == "de" }
    return (Locale.preferredLanguages.first ?? "").lowercased().hasPrefix("de")
}
