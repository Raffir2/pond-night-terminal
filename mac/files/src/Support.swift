// Small helpers shared by everything: paths, JSON files, running programs, printing.
import Foundation

enum Paths {
    /// The install folder: where this program lies.
    static let root: URL = {
        let exe = Bundle.main.executableURL ?? URL(fileURLWithPath: CommandLine.arguments[0])
        return exe.resolvingSymlinksInPath().deletingLastPathComponent()
    }()
    static let home = FileManager.default.homeDirectoryForCurrentUser
    static let binary = root.appendingPathComponent("animals")
    static let config = root.appendingPathComponent("config.json")
    static let state = root.appendingPathComponent("state.json")
    static let installOptions = root.appendingPathComponent("install.json")
    static let shellState = root.appendingPathComponent("shell-state")       // read by shell.zsh
    static let ghosttyConf = root.appendingPathComponent("ghostty.conf")     // included by Ghostty's config
    static let log = root.appendingPathComponent("animals.log")
    static let backups = root.appendingPathComponent("backups")
    static let versionFile = root.appendingPathComponent("VERSION")
    static let starshipToml = root.appendingPathComponent("starship.toml")
    static let starshipUserToml = root.appendingPathComponent("starship.user.toml")
    static let stillPicture = root.appendingPathComponent("koi-still.png")   // shown on a low battery
    static let shellSnippet = root.appendingPathComponent("shell.zsh")
    static let claudeDir: URL = {
        if let dir = ProcessInfo.processInfo.environment["CLAUDE_CONFIG_DIR"], !dir.isEmpty { return URL(fileURLWithPath: dir) }
        return home.appendingPathComponent(".claude")
    }()
    static let usageLive = home.appendingPathComponent(".claude/usage-live.json")
    static let usageLiveShell = home.appendingPathComponent(".claude/usage-live.env")   // the same, for shell.zsh
}

let version: String = readText(Paths.versionFile)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? "0.0.0"
let repo = "Raffir2/pond-night-terminal"

struct Failure: Error, CustomStringConvertible {
    let description: String
    init(_ text: String) { description = text }
}

func readText(_ url: URL) -> String? { try? String(contentsOf: url, encoding: .utf8) }

/// Writes via a temporary file, so a reader never sees half a file.
func writeText(_ url: URL, _ text: String) throws {
    try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
    try text.write(to: url, atomically: true, encoding: .utf8)
}

func readJson(_ url: URL) -> [String: Any]? {
    guard let data = try? Data(contentsOf: url) else { return nil }
    return (try? JSONSerialization.jsonObject(with: data)) as? [String: Any]
}

func jsonText(_ object: Any, pretty: Bool = true) throws -> String {
    let options: JSONSerialization.WritingOptions = pretty ? [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes] : [.withoutEscapingSlashes]
    let data = try JSONSerialization.data(withJSONObject: object, options: options)
    return String(decoding: data, as: UTF8.self)
}

func exists(_ url: URL) -> Bool { FileManager.default.fileExists(atPath: url.path) }
func now() -> Double { Date().timeIntervalSince1970 }

struct RunResult { let status: Int32; let output: String }

/// Runs a program and waits for it; output is stdout (and stderr when `mergeErrors`).
@discardableResult
func run(_ program: String, _ arguments: [String] = [], mergeErrors: Bool = false) -> RunResult {
    let process = Process()
    process.executableURL = URL(fileURLWithPath: program)
    process.arguments = arguments
    let pipe = Pipe()
    process.standardOutput = pipe
    process.standardError = mergeErrors ? pipe : FileHandle.nullDevice
    do { try process.run() } catch { return RunResult(status: 127, output: "") }
    let data = pipe.fileHandleForReading.readDataToEndOfFile()
    process.waitUntilExit()
    return RunResult(status: process.terminationStatus, output: String(decoding: data, as: UTF8.self))
}

/// Starts a program and does not wait for it (it outlives this process).
func launch(_ program: String, _ arguments: [String]) {
    let process = Process()
    process.executableURL = URL(fileURLWithPath: program)
    process.arguments = arguments
    process.standardInput = FileHandle.nullDevice
    process.standardOutput = FileHandle.nullDevice
    process.standardError = FileHandle.nullDevice
    try? process.run()
}

/// Full path of a program on PATH (plus the usual Homebrew and user folders), or nil.
func which(_ name: String) -> String? {
    let path = ProcessInfo.processInfo.environment["PATH"] ?? ""
    let extra = ["/opt/homebrew/bin", "/usr/local/bin", Paths.home.appendingPathComponent(".local/bin").path]
    let folders = path.split(separator: ":").map(String.init) + extra
    return folders.map { "\($0)/\(name)" }.first { FileManager.default.isExecutableFile(atPath: $0) }
}

/// The background task has no terminal, so failures go to animals.log (kept small).
func logError(_ context: String, _ message: String) {
    let formatter = DateFormatter()
    formatter.dateFormat = "yyyy-MM-dd HH:mm:ss"
    let line = "\(formatter.string(from: Date())) [\(context)] \(message)\n"
    let old = readText(Paths.log) ?? ""
    try? writeText(Paths.log, (old.utf8.count > 64 * 1024 ? "" : old) + line)
}

func timestamp() -> String {
    let formatter = DateFormatter()
    formatter.dateFormat = "yyyyMMdd-HHmmss"
    return formatter.string(from: Date())
}

func clock(_ date: Date) -> String {
    let formatter = DateFormatter()
    formatter.dateFormat = "HH:mm"
    return formatter.string(from: date)
}

/// Copies a file into backups/ before it gets changed; returns the copy's path.
func backup(_ url: URL, as name: String) -> String? {
    guard exists(url) else { return nil }
    let copy = Paths.backups.appendingPathComponent("\(name)-\(timestamp())")
    do {
        try FileManager.default.createDirectory(at: Paths.backups, withIntermediateDirectories: true)
        try FileManager.default.copyItem(at: url, to: copy)
        return copy.path
    } catch { return nil }
}

func pad(_ text: String, _ width: Int) -> String { text.count >= width ? text : text + String(repeating: " ", count: width - text.count) }

func number(_ value: Double) -> String {
    let text = String(format: "%.3f", locale: Locale(identifier: "en_US_POSIX"), value)
    let trimmed = text.replacingOccurrences(of: #"\.?0+$"#, with: "", options: .regularExpression)
    return trimmed.isEmpty ? "0" : trimmed
}
