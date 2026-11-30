// Claude Code: the status line (with usage limits), notifications, and the entries in its settings.json.
import Foundation

enum Claude {
    static var statusCommand: String { "\"\(Paths.binary.path)\" statusline" }
    static var notifyCommand: String { "\"\(Paths.binary.path)\" notify" }

    static func stdinJson() -> [String: Any] {
        let data = FileHandle.standardInput.readDataToEndOfFile()
        return (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] ?? [:]
    }

    // -- status line --------------------------------------------------------------------
    // account · model · context · 5h / weekly usage (+ reset times) · folder
    // Usage comes from the JSON Claude Code hands every status line on stdin (rate_limits; only
    // present on Claude.ai subscriptions, after the first reply of a session). The numbers are
    // also saved to ~/.claude/usage-live.json (+ .env) for the terminal prompt.

    static let dim = "\u{1B}[2m", reset = "\u{1B}[0m", green = "\u{1B}[32m", yellow = "\u{1B}[33m", red = "\u{1B}[31m", cyan = "\u{1B}[36m"

    struct Limit {
        let percent: Double?
        let resetsAt: Date?

        /// resets_at arrives as epoch seconds (or an ISO string)
        init(_ raw: [String: Any]?) {
            percent = (raw?["used_percentage"] as? NSNumber ?? raw?["utilization"] as? NSNumber)?.doubleValue
            if let seconds = raw?["resets_at"] as? NSNumber { resetsAt = Date(timeIntervalSince1970: seconds.doubleValue) }
            else if let iso = raw?["resets_at"] as? String { resetsAt = parseIso(iso) }
            else { resetsAt = nil }
        }
        var iso: Any { resetsAt.map { isoText($0) as Any } ?? NSNull() }
        var epoch: Int { resetsAt.map { Int($0.timeIntervalSince1970) } ?? 0 }
    }

    static func resetText(_ date: Date?, withDay: Bool) -> String? {
        guard let date = date, date > Date() else { return nil }
        // weekday in your system language (Mo / Mon ...) when the reset is more than 20 h away
        guard withDay && date.timeIntervalSinceNow > 20 * 3600 else { return clock(date) }
        let formatter = DateFormatter()
        formatter.locale = Locale.current
        formatter.dateFormat = "EEE"
        return "\(formatter.string(from: date).replacingOccurrences(of: ".", with: "")) \(clock(date))"
    }

    static func statusLine() throws {
        let input = stdinJson()
        let config = Config.load()
        let warn = config.num("warn"), hot = config.num("hot")
        func color(_ p: Double) -> String { p >= hot ? red : p >= warn ? yellow : green }
        func usage(_ label: String, _ limit: Limit, withDay: Bool) -> String? {
            guard let p = limit.percent else { return nil }
            let r = resetText(limit.resetsAt, withDay: withDay).map { "\(dim) ↻ \($0)\(reset)" } ?? ""
            return "\(label) \(color(p))\(Int(p.rounded()))%\(reset)\(r)"
        }

        let accountFile = Paths.claudeDir == Paths.home.appendingPathComponent(".claude") ? Paths.home.appendingPathComponent(".claude.json") : Paths.claudeDir.appendingPathComponent(".claude.json")
        let account = readJson(accountFile)?["oauthAccount"] as? [String: Any] ?? [:]
        let email = account["emailAddress"] as? String
        let accountName = email.flatMap { $0.split(separator: "@").first.map(String.init) } ?? account["displayName"] as? String ?? "?"

        let limits = input["rate_limits"] as? [String: Any] ?? [:]
        let five = Limit(limits["five_hour"] as? [String: Any]), week = Limit(limits["seven_day"] as? [String: Any])
        if five.percent != nil || week.percent != nil {
            shareUsage(five: five, week: week, account: accountName, uuid: account["accountUuid"] as? String, config: config)
        }

        let window = input["context_window"] as? [String: Any] ?? [:]
        let context: Double? = (window["used_percentage"] as? NSNumber)?.doubleValue ?? {
            guard let used = window["current_usage"] as? [String: Any], let size = (window["context_window_size"] as? NSNumber)?.doubleValue, size > 0 else { return nil }
            let tokens = ["input_tokens", "cache_creation_input_tokens", "cache_read_input_tokens"].map { (used[$0] as? NSNumber)?.doubleValue ?? 0 }
            return tokens.reduce(0, +) / size * 100
        }()

        let model = input["model"] as? [String: Any]
        let folder = (input["workspace"] as? [String: Any])?["current_dir"] as? String ?? input["cwd"] as? String ?? ""
        let modelParts = [model?["display_name"] as? String ?? model?["id"] as? String,
                          (input["effort"] as? [String: Any])?["level"] as? String,
                          (input["fast_mode"] as? Bool ?? false) ? "fast" : nil]
        let part: [String: String?] = [
            "account": "\(cyan)\(accountName)\(reset)",
            "model": modelParts.compactMap { $0 }.joined(separator: " "),
            "context": context.map { "ctx \(color($0))\(Int($0.rounded()))%\(reset)" },
            "5h": usage("5h", five, withDay: false),
            "week": usage("wk", week, withDay: true),
            "folder": folder.isEmpty ? nil : "\(dim)\(URL(fileURLWithPath: folder).lastPathComponent)\(reset)",
        ]
        let shown = config.list("statusline").compactMap { part[$0] ?? nil }.filter { !$0.isEmpty }
        print(shown.joined(separator: "\(dim) · \(reset)"), terminator: "")
    }

    /// Hands the live numbers to the terminal prompt; warns once when a limit crosses the red
    /// threshold (the next warning only after that window has reset, remembered by its reset time).
    static func shareUsage(five: Limit, week: Limit, account: String, uuid: String?, config: Config) {
        let previous = readJson(Paths.usageLive)
        let told = previous?["alerted"] as? [String: Any] ?? [:]
        let mayAlert = config.bool("notify-usage") && config.text("notify") != "off"
        let hot = config.num("hot")
        let windows: [(key: String, limit: Limit)] = [("five", five), ("week", week)]
        let due = windows.filter { w in
            guard mayAlert, let p = w.limit.percent, p >= hot else { return false }
            return told[w.key] as? String != (w.limit.iso as? String ?? "unknown")
        }
        let alerted = Dictionary(uniqueKeysWithValues: windows.map { w -> (String, Any) in
            due.contains { $0.key == w.key } ? (w.key, w.limit.iso as? String ?? "unknown") : (w.key, told[w.key] ?? NSNull())
        })
        func entry(_ l: Limit) -> [String: Any] { ["percent": l.percent.map { $0 as Any } ?? NSNull(), "resetsAt": l.iso] }
        let content: [String: Any] = ["account": account, "accountUuid": uuid ?? NSNull(), "five": entry(five), "week": entry(week), "alerted": alerted]

        // The status line runs several times a second while Claude works: only write when a number
        // changed, or every 30 s so the prompt can tell the data is fresh.
        let previousAt = (previous?["at"] as? NSNumber)?.doubleValue ?? 0
        let unchanged = previous.map { NSDictionary(dictionary: $0.filter { $0.key != "at" }).isEqual(to: content) } ?? false
        if unchanged && now() * 1000 - previousAt < 30000 { return }
        let stamped = content.merging(["at": Int(now() * 1000)]) { _, new in new }
        func shell(_ l: Limit) -> String { l.percent.map { String(Int($0.rounded())) } ?? "" }
        let lines = ["at=\(Int(now()))", "five=\(shell(five))", "fiveReset=\(five.epoch)", "week=\(shell(week))", "weekReset=\(week.epoch)"]
        do {
            try writeText(Paths.usageLive, try jsonText(stamped, pretty: false))
            try writeText(Paths.usageLiveShell, lines.joined(separator: "\n") + "\n")
        } catch { return }   // try again next time; and no warning before the "already told you" mark is on disk
        guard let alert = due.last, let percent = alert.limit.percent else { return }
        let german = isGerman(config)
        let what = alert.key == "five" ? (german ? "5-Stunden-Fenster" : "5-hour window") : (german ? "Wochenlimit" : "Weekly limit")
        let resets = resetText(alert.limit.resetsAt, withDay: alert.key == "week").map { german ? " · Reset \($0)" : " · resets \($0)" } ?? ""
        toast(title: german ? "Claude-Limit fast erreicht" : "Claude limit almost reached",
              body: "\(what): \(Int(percent.rounded())) %\(resets)", kind: "usage", sound: config.bool("notify-sound"), always: true)
    }

    // -- notifications ------------------------------------------------------------------
    // Hook for Stop + Notification: a macOS notification when Claude is done or needs you, but
    // only if you are not already looking at the terminal.

    static func notify() {
        let config = Config.load()
        let mode = config.text("notify")
        if mode == "off" { return }
        let input = stdinJson()
        let event = input["hook_event_name"] as? String ?? "Stop"
        let folder = input["cwd"] as? String ?? FileManager.default.currentDirectoryPath
        let project = URL(fileURLWithPath: folder).lastPathComponent
        let german = isGerman(config)
        let sound = config.bool("notify-sound")
        if event == "Notification" {
            let message = input["message"] as? String ?? ""
            // "waiting for your input" follows every finished turn a minute later: the Stop notification covered it
            if message.range(of: "waiting for your input", options: .caseInsensitive) != nil || input["notification_type"] as? String == "idle_prompt" { return }
            let fallback = german ? "Rückfrage" : "Question"
            toast(title: "\(german ? "Claude braucht dich" : "Claude needs you") · \(project)", body: oneLine(message.isEmpty ? fallback : message, 200), kind: "ask", sound: sound)
            return
        }
        if input["stop_hook_active"] as? Bool == true || mode == "ask" { return }
        let said = lastAssistantText(input)
        let fallback = german ? "Antwort ist da." : "The answer is ready."
        toast(title: "\(german ? "Claude ist fertig" : "Claude is done") · \(project)", body: oneLine(said.isEmpty ? fallback : said, 180), kind: "done", sound: sound)
    }

    /// The last thing Claude said (from the hook input or the end of the transcript).
    static func lastAssistantText(_ input: [String: Any]) -> String {
        if let message = input["last_assistant_message"] as? String { return message }
        guard let path = input["transcript_path"] as? String, let file = FileHandle(forReadingAtPath: path) else { return "" }
        defer { file.closeFile() }
        let size = file.seekToEndOfFile(), length = min(size, 256 * 1024)
        file.seek(toFileOffset: size - length)
        let tail = String(decoding: file.readDataToEndOfFile(), as: UTF8.self)
        for line in tail.split(separator: "\n").reversed() {
            guard let entry = (try? JSONSerialization.jsonObject(with: Data(line.utf8))) as? [String: Any], entry["type"] as? String == "assistant",
                  let content = (entry["message"] as? [String: Any])?["content"] as? [[String: Any]] else { continue }
            let texts = content.filter { $0["type"] as? String == "text" }.compactMap { $0["text"] as? String }
            if !texts.isEmpty { return texts.joined(separator: " ") }
        }
        return ""
    }

    static func oneLine(_ text: String, _ limit: Int) -> String {
        let plain = text.replacingOccurrences(of: "```[\\s\\S]*?```", with: " ", options: .regularExpression)
            .replacingOccurrences(of: "[*_`#>|]", with: "", options: .regularExpression)
            .replacingOccurrences(of: "\\s+", with: " ", options: .regularExpression)
            .trimmingCharacters(in: .whitespaces)
        return plain.count > limit ? String(plain.prefix(limit - 1)) + "…" : plain
    }

    /// Shows a macOS notification without waiting for it. "done" / "ask" stay silent while the
    /// app Claude Code runs in is in front and you were active in the last minute.
    static func toast(title: String, body: String, kind: String, sound: Bool, always: Bool = false) {
        if !always {
            let host = ProcessInfo.processInfo.environment["__CFBundleIdentifier"] ?? Ghostty.bundleId
            if Probe.frontmostBundleId() == host && Probe.idleSeconds() < 60 { return }
        }
        let name = kind == "done" ? "Glass" : "Ping"
        let show = "display notification (item 2 of argv) with title (item 1 of argv)" + (sound ? " sound name (item 3 of argv)" : "")
        launch("/usr/bin/osascript", ["-e", "on run argv", "-e", show, "-e", "end run", title, body, name])
    }

    // -- settings.json ------------------------------------------------------------------
    // Adds the status line and the notification hooks to Claude Code's settings.json (or removes
    // them again). A copy of the file is saved to backups/ first.

    static func isOurs(_ command: Any?, _ what: String) -> Bool {
        guard let text = command as? String else { return false }
        return text.contains(Paths.binary.path) && text.hasSuffix(what)
    }

    static func mergeSettings(mode: String, withNotify: Bool) throws {
        guard mode == "install" || mode == "remove" else { throw Failure("usage: animals claude-settings install [--no-notify] | remove") }
        let file = Paths.claudeDir.appendingPathComponent("settings.json")
        let existed = exists(file)
        if mode == "remove" && !existed { return }
        let text = (readText(file) ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        let parsed: Any = text.isEmpty ? [String: Any]() : (try? JSONSerialization.jsonObject(with: Data(text.utf8))) ?? NSNull()
        guard let settings = parsed as? [String: Any] else { throw Failure("\(file.path) is not a JSON object, nothing changed.") }

        let oldHooks = settings["hooks"] as? [String: Any] ?? [:]
        let hooks = ["Stop", "Notification"].reduce(oldHooks) { all, event in
            let others = (all[event] as? [[String: Any]] ?? []).compactMap { entry -> [String: Any]? in
                let kept = (entry["hooks"] as? [[String: Any]] ?? []).filter { !isOurs($0["command"], "notify") }
                return kept.isEmpty ? nil : entry.merging(["hooks": kept]) { _, new in new }
            }
            let hook: [String: Any] = ["type": "command", "command": notifyCommand, "timeout": 10]
            let mine: [[String: Any]] = mode == "install" && withNotify ? [event == "Notification" ? ["matcher": "", "hooks": [hook]] : ["hooks": [hook]]] : []
            let entries = others + mine
            return entries.isEmpty ? all.filter { $0.key != event } : all.merging([event: entries]) { _, new in new }
        }
        let withHooks = hooks.isEmpty ? settings.filter { $0.key != "hooks" } : settings.merging(["hooks": hooks]) { _, new in new }

        let previous = (settings["statusLine"] as? [String: Any])?["command"] as? String
        let result: [String: Any]
        var notes = [String]()
        if mode == "install" {
            if let old = previous, old != statusCommand { notes.append("replaced your previous status line (\(old)); it is still in the backup") }
            result = withHooks.merging(["statusLine": ["type": "command", "command": statusCommand, "padding": 0]]) { _, new in new }
        } else {
            result = isOurs(previous, "statusline") ? withHooks.filter { $0.key != "statusLine" } : withHooks
        }
        if let copy = backup(file, as: "claude-settings") { notes.append("backup: \(copy)") }
        try writeText(file, try jsonText(result) + "\n")
        let what = withNotify || mode == "remove" ? "status line + notifications" : "status line"
        print("Claude Code: \(what) \(mode == "install" ? "set up" : "removed") in \(file.path)")
        notes.forEach { print("  \($0)") }
    }
}

func parseIso(_ text: String) -> Date? {
    let fractional = ISO8601DateFormatter()
    fractional.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
    return fractional.date(from: text) ?? ISO8601DateFormatter().date(from: text)
}

func isoText(_ date: Date) -> String {
    let formatter = ISO8601DateFormatter()
    formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
    return formatter.string(from: date)
}
