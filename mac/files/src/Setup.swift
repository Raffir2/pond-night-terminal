// `animals install | uninstall | update`: the parts of the setup outside the install folder.
import Foundation

enum Setup {
    static var zshrc: URL {
        let dir = ProcessInfo.processInfo.environment["ZDOTDIR"].flatMap { $0.isEmpty ? nil : URL(fileURLWithPath: $0) } ?? Paths.home
        return dir.appendingPathComponent(".zshrc")
    }
    static var shellLine: String { "[ -r \"\(Paths.shellSnippet.path)\" ] && source \"\(Paths.shellSnippet.path)\"" }
    static func shellLineInstalled() -> Bool { (readText(zshrc) ?? "").contains(Paths.shellSnippet.path) }

    static func install(_ state: State, _ config: Config) throws {
        // a first install switches the animals on; a repeat (update) keeps your on/off choice
        let first = !exists(Paths.state)
        let start = state.with { if first { $0.enabled = true }; $0.autoPaused = false; $0.pauseReason = "" }
        let copy = try Ghostty.addInclude()
        let shown = try saved(try apply(start, config), config)
        updatePromptConfig(config)
        try Task.install()
        Task.sync(shown, config)
        // `animals` command, prompt and tools in zsh
        if !shellLineInstalled() {
            _ = backup(zshrc, as: "zshrc")
            let old = readText(zshrc) ?? ""
            try writeText(zshrc, old + (old.isEmpty || old.hasSuffix("\n") ? "" : "\n") + shellLine + "\n")
        }
        print("installed. Ghostty config: \(Ghostty.userConfig.path)\(copy.map { " (backup: \($0))" } ?? "")")
        statusLines(shown, config).forEach { print($0) }
    }

    static func uninstall() throws {
        Task.remove()
        try Ghostty.removeInclude()
        try? FileManager.default.removeItem(at: Paths.ghosttyConf)
        Ghostty.reload()
        if let old = readText(zshrc), old.contains(Paths.shellSnippet.path) {
            _ = backup(zshrc, as: "zshrc")
            try writeText(zshrc, old.components(separatedBy: "\n").filter { !$0.contains(Paths.shellSnippet.path) }.joined(separator: "\n"))
        }
        print("uninstalled (files in \(Paths.root.path) are left in place).")
    }

    static func newer(_ a: String, than b: String) -> Bool {
        let x = a.split(separator: ".").map { Int($0) ?? 0 }, y = b.split(separator: ".").map { Int($0) ?? 0 }
        for i in 0..<max(x.count, y.count) {
            let l = i < x.count ? x[i] : 0, r = i < y.count ? y[i] : 0
            if l != r { return l > r }
        }
        return false
    }

    /// Newest version from GitHub: download the zip and let its installer copy and rebuild
    /// (your settings, the look and your on/off choice stay as they are).
    static func update(force: Bool) throws {
        let check = run("/usr/bin/curl", ["-fsSL", "--max-time", "20", "https://raw.githubusercontent.com/\(repo)/main/mac/files/VERSION"])
        let remote = check.output.trimmingCharacters(in: .whitespacesAndNewlines)
        guard check.status == 0, !remote.isEmpty else { print("animals: could not reach GitHub."); return }
        guard force || newer(remote, than: version) else { print("animals: up to date (version \(version))."); return }
        print("animals: updating \(version) -> \(remote) ...")
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("pond-night-update-\(UUID().uuidString.prefix(8))")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let zip = folder.appendingPathComponent("main.zip").path
        guard run("/usr/bin/curl", ["-fsSL", "--max-time", "120", "-o", zip, "https://github.com/\(repo)/archive/refs/heads/main.zip"]).status == 0,
              run("/usr/bin/unzip", ["-q", zip, "-d", folder.path]).status == 0 else { print("animals: update failed: download"); return }
        let installer = folder.appendingPathComponent("pond-night-terminal-main/mac/install.sh")
        guard exists(installer) else { print("animals: update failed: mac/install.sh not found in the download"); return }
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/bin/bash")
        process.arguments = [installer.path, "--update", "--dir", Paths.root.path]
        try process.run()
        process.waitUntilExit()
    }
}
