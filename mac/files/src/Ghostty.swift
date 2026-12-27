// Ghostty: the settings file this setup owns (ghostty.conf), the shader it points to, reloading.
//
// Ghostty's own config file gets exactly one line, `config-file = ?<here>/ghostty.conf`.
// Everything else (the Pond Night look and the shader) is in that generated file, so your
// config is never rewritten. Ghostty reloads its config on SIGUSR2: changes show at once.
import AppKit

/// What was chosen at the first install (install.json); updates and `animals` stick to it.
struct InstallOptions {
    let noLook: Bool, noClaude: Bool, noNotify: Bool, keepShell: Bool

    static func load() -> InstallOptions {
        let o = readJson(Paths.installOptions) ?? [:]
        func flag(_ key: String) -> Bool { o[key] as? Bool ?? false }
        return InstallOptions(noLook: flag("noLook"), noClaude: flag("noClaude"), noNotify: flag("noNotify"), keepShell: flag("keepShell"))
    }
}

enum Ghostty {
    static let bundleId = "com.mitchellh.ghostty"
    static let app = "/Applications/Ghostty.app"
    static var cli: String? {
        let inApp = "\(app)/Contents/MacOS/ghostty"
        return FileManager.default.isExecutableFile(atPath: inApp) ? inApp : which("ghostty")
    }

    /// Ghostty's config file: the one that exists, or the standard place for a new one.
    /// Set TERMINAL_ANIMALS_GHOSTTY_CONFIG to point somewhere else.
    static var userConfig: URL {
        let env = ProcessInfo.processInfo.environment
        if let custom = env["TERMINAL_ANIMALS_GHOSTTY_CONFIG"], !custom.isEmpty { return URL(fileURLWithPath: custom) }
        let xdg = env["XDG_CONFIG_HOME"].flatMap { $0.isEmpty ? nil : URL(fileURLWithPath: $0) } ?? Paths.home.appendingPathComponent(".config")
        let support = Paths.home.appendingPathComponent("Library/Application Support/com.mitchellh.ghostty")
        let candidates = [xdg.appendingPathComponent("ghostty/config.ghostty"), xdg.appendingPathComponent("ghostty/config"),
                          support.appendingPathComponent("config.ghostty"), support.appendingPathComponent("config")]
        return candidates.first(where: exists) ?? candidates[0]
    }

    static var includeLine: String { "config-file = ?\(Paths.ghosttyConf.path)" }

    static func hasInclude() -> Bool { (readText(userConfig) ?? "").contains(Paths.ghosttyConf.path) }

    static func addInclude() throws -> String? {
        if hasInclude() { return nil }
        let copy = backup(userConfig, as: "ghostty-config")
        let old = readText(userConfig) ?? ""
        let separator = old.isEmpty || old.hasSuffix("\n") ? "" : "\n"
        try writeText(userConfig, old + separator + "# Pond Night Terminal (look + ASCII animals); remove with: animals uninstall\n" + includeLine + "\n")
        return copy
    }

    static func removeInclude() throws {
        guard let old = readText(userConfig), old.contains(Paths.ghosttyConf.path) else { return }
        _ = backup(userConfig, as: "ghostty-config")
        let kept = old.components(separatedBy: "\n").filter { !$0.contains(Paths.ghosttyConf.path) && !$0.hasPrefix("# Pond Night Terminal (look") }
        try writeText(userConfig, kept.joined(separator: "\n"))
    }

    /// The "Pond Night" look: colours as in the Windows scheme, padding, cursor.
    static let look = [
        "background = #0A0B12", "foreground = #D6D9E6", "cursor-color = #F4C42C",
        "selection-background = #2A3350", "selection-foreground = #F4F0E6",
        "palette = 0=#1A1C28", "palette = 1=#DE4228", "palette = 2=#5CC77A", "palette = 3=#EEB640",
        "palette = 4=#3287FF", "palette = 5=#E838B6", "palette = 6=#6EC4DC", "palette = 7=#C9CCD9",
        "palette = 8=#5A607A", "palette = 9=#FF6E52", "palette = 10=#8CE6A4", "palette = 11=#FFD27A",
        "palette = 12=#7DB0FF", "palette = 13=#FF8AD8", "palette = 14=#8FE3EE", "palette = 15=#F4F0E6",
        "window-padding-x = 14", "window-padding-y = 10", "window-theme = dark",
        "cursor-style = bar", "bold-color = bright",
    ]

    /// Is zsh what a new Ghostty window starts anyway?
    static var loginShellIsZsh: Bool {
        guard let entry = getpwuid(getuid()), let shell = entry.pointee.pw_shell else { return false }
        return String(cString: shell).hasSuffix("/zsh")
    }

    /// The still picture as Ghostty's own background image: drawn as a plain texture, no shader at all.
    /// Not with --no-look: the picture has the dark Pond Night background.
    static func pictureLines() -> [String] {
        guard exists(Paths.stillPicture) else { return [] }
        return ["background-image = \(Paths.stillPicture.path)", "background-image-fit = cover", "background-image-position = bottom-right"]
    }

    static func writeConf(shader: URL?, picture: Bool = false, config: Config) throws {
        let options = InstallOptions.load()
        let head = ["# Written by `animals` (Pond Night Terminal). Do not edit: it is rewritten on every change.",
                    "# Your own settings belong in \(userConfig.path)."]
        let lookLines = options.noLook ? [] : look
        // prompt, tools and the `animals` command are set up for zsh (macOS' standard shell)
        let shellLines = options.keepShell || loginShellIsZsh ? [] : ["command = /bin/zsh"]
        let animate = config.text("motion") == "smooth" ? "true" : "false"
        let shaderLines = shader.map { ["custom-shader = \($0.path)", "custom-shader-animation = \(animate)"] } ?? []
        try writeText(Paths.ghosttyConf, (head + lookLines + shellLines + shaderLines + (picture && !options.noLook ? pictureLines() : [])).joined(separator: "\n") + "\n")
    }

    static var pids: [Int32] {
        run("/usr/bin/pgrep", ["-x", "ghostty"]).output.split(separator: "\n").compactMap { Int32($0) }
    }

    static func reload() { pids.forEach { _ = kill($0, SIGUSR2) } }

    static var version: String? {
        guard let cli = cli else { return nil }
        let first = run(cli, ["+version"]).output.split(separator: "\n").first.map(String.init) ?? ""
        return first.range(of: #"\d+\.\d+(\.\d+)?"#, options: .regularExpression).map { String(first[$0]) }
    }
}

enum Shader {
    static func file(slot: String) -> URL { Paths.root.appendingPathComponent("active-\(slot).glsl") }

    static func scale(_ config: Config) -> Double {
        if let fixed = Double(config.text("scale")) { return fixed }
        return Double(NSScreen.main?.backingScaleFactor ?? 2)
    }

    /// The complete shader: your settings as #defines, the glyph bitmaps, the shared core.
    static func source(animal: Int, config: Config) throws -> String {
        guard let glyphs = readText(Paths.root.appendingPathComponent("glyphs.glsl")),
              let core = readText(Paths.root.appendingPathComponent("animals-core.glsl")) else {
            throw Failure("animals-core.glsl / glyphs.glsl are missing in \(Paths.root.path) - run the installer again")
        }
        func f(_ x: Double) -> String { String(format: "%.4f", locale: Locale(identifier: "en_US_POSIX"), x) }
        let motion = ["smooth", "eco", "still"].firstIndex(of: config.text("motion")) ?? 0
        let defines = [
            "// written by animals: \(animalNames[animal])",
            "#define ANIMAL \(animal)",
            "#define INTENSITY \(f(config.num("intensity")))",
            "#define DENSITY \(f(config.num("density")))",
            "#define SPEED \(f(config.num("speed")))",
            "#define TEXT_HALO \(f(config.num("text-halo")))",
            "#define MOTION \(motion)",
            "#define STILL_AT \(f(Double(Int.random(in: 30..<900))))",   // which moment a still picture shows
            "#define SCALE \(f(scale(config)))",
        ]
        return defines.joined(separator: "\n") + "\n" + glyphs + "\n" + core
    }
}

/// Brings Ghostty in line with state + settings; returns the state to save.
/// The one place that starts the shader, so also the one that keeps it from starting on a low battery.
func apply(_ wanted: State, _ config: Config) throws -> State {
    let isTooLow = wanted.backdrop == .animals && isBatteryLow(config)
    let state = isTooLow ? wanted.with { $0.autoPaused = true; $0.pauseReason = lowBatteryReason } : wanted
    guard state.backdrop == .animals else {
        try Ghostty.writeConf(shader: nil, picture: state.backdrop == .picture, config: config)
        Ghostty.reload()
        return state
    }
    // alternate between two file names, so a change is never mistaken for "same shader as before"
    let next = state.with { $0.slot = state.slot == "a" ? "b" : "a"; $0.lastSwitch = now().rounded() }
    let file = Shader.file(slot: next.slot)
    try writeText(file, try Shader.source(animal: next.animal, config: config))
    try Ghostty.writeConf(shader: file, config: config)
    Ghostty.reload()
    return next
}
