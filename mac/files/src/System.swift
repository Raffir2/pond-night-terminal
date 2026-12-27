// What the Mac is doing right now (idle, battery, windows) and the background task.
import AppKit
import IOKit.ps

enum Probe {
    static func idleSeconds() -> Double {
        guard let anyInput = CGEventType(rawValue: ~0) else { return 0 }
        return CGEventSource.secondsSinceLastEventType(.combinedSessionState, eventType: anyInput)
    }

    static func onBattery() -> Bool {
        guard let info = IOPSCopyPowerSourcesInfo()?.takeRetainedValue(),
              let source = IOPSGetProvidingPowerSourceType(info)?.takeUnretainedValue() else { return false }
        return (source as String) == kIOPMBatteryPowerKey
    }

    /// Charge of the built-in battery in percent; nil on a Mac without one.
    static func batteryPercent() -> Double? {
        guard let info = IOPSCopyPowerSourcesInfo()?.takeRetainedValue(),
              let sources = IOPSCopyPowerSourcesList(info)?.takeRetainedValue() as? [CFTypeRef] else { return nil }
        let details = sources.compactMap { IOPSGetPowerSourceDescription(info, $0)?.takeUnretainedValue() as? [String: Any] }
        guard let battery = details.first(where: { $0[kIOPSTypeKey] as? String == kIOPSInternalBatteryType }),
              let current = (battery[kIOPSCurrentCapacityKey] as? NSNumber)?.doubleValue,
              let full = (battery[kIOPSMaxCapacityKey] as? NSNumber)?.doubleValue, full > 0 else { return nil }
        return current / full * 100
    }

    struct Window { let owner: String; let pid: Int32; let bounds: CGRect; let onScreen: Bool }

    /// Normal app windows of all apps (needs no permission: names of apps and positions only).
    static func windows() -> [Window] {
        let raw = CGWindowListCopyWindowInfo([.optionAll, .excludeDesktopElements], kCGNullWindowID) as? [[String: Any]] ?? []
        return raw.compactMap { w in
            guard (w[kCGWindowLayer as String] as? Int) == 0,
                  let box = w[kCGWindowBounds as String] as? [String: Any],
                  let bounds = CGRect(dictionaryRepresentation: box as CFDictionary),
                  bounds.width >= 200, bounds.height >= 100 else { return nil }
            return Window(owner: w[kCGWindowOwnerName as String] as? String ?? "",
                          pid: Int32(w[kCGWindowOwnerPID as String] as? Int ?? 0),
                          bounds: bounds, onScreen: w[kCGWindowIsOnscreen as String] as? Bool ?? false)
        }
    }

    static func isTerminal(_ w: Window) -> Bool { w.owner == "Ghostty" }

    /// 0 = no terminal window open, 1 = open but none on screen (minimised, hidden, other Space), 2 = on screen
    static func terminalWindows(_ all: [Window]) -> Int {
        let mine = all.filter(isTerminal)
        return mine.isEmpty ? 0 : mine.contains { $0.onScreen } ? 2 : 1
    }

    static func displays() -> [CGRect] {
        var count: UInt32 = 0
        CGGetActiveDisplayList(0, nil, &count)
        var ids = [CGDirectDisplayID](repeating: 0, count: Int(count))
        CGGetActiveDisplayList(count, &ids, &count)
        return ids.map { CGDisplayBounds($0) }
    }

    /// Another app covers a whole display, and no terminal window shows on a different display.
    static func fullscreenAppInFront(_ all: [Window]) -> Bool {
        guard let front = NSWorkspace.shared.frontmostApplication, front.bundleIdentifier != Ghostty.bundleId else { return false }
        if front.bundleIdentifier == "com.apple.finder" { return false }
        let screens = displays()
        let covered = screens.filter { screen in
            all.contains { $0.pid == front.processIdentifier && $0.onScreen && $0.bounds.insetBy(dx: -1, dy: -1).contains(screen) }
        }
        guard !covered.isEmpty else { return false }
        let beside = all.contains { w in
            isTerminal(w) && w.onScreen && !covered.contains { $0.contains(CGPoint(x: w.bounds.midX, y: w.bounds.midY)) }
        }
        return !beside   // a terminal on the other display is still in view
    }

    static func frontmostBundleId() -> String { NSWorkspace.shared.frontmostApplication?.bundleIdentifier ?? "" }
}

/// Battery below `still-below`, whether it is charging or not.
func isBatteryLow(_ config: Config) -> Bool {
    let limit = config.num("still-below")
    guard limit > 0, let percent = Probe.batteryPercent() else { return false }
    return percent < limit
}

/// Why the animals should be paused right now; "" = they should run.
func pauseReason(_ state: State, _ config: Config) -> String {
    if now() < state.snoozeUntil { return "snooze" }
    if isBatteryLow(config) { return lowBatteryReason }   // before the others: the picture costs nothing, so it may stay
    if config.bool("pause-battery") && Probe.onBattery() { return "battery" }
    if config.bool("pause-hidden") || config.bool("gamemode") {
        let all = Probe.windows()
        if config.bool("pause-hidden") && Probe.terminalWindows(all) == 1 { return "hidden" }
        if config.bool("gamemode") && Probe.fullscreenAppInFront(all) { return "game" }
    }
    let idleMinutes = config.num("pause-idle")
    if idleMinutes > 0 && Probe.idleSeconds() >= idleMinutes * 60 { return "idle" }
    return ""
}

/// The background task: launchd starts `animals tick` every minute (a few milliseconds when
/// nothing is to do). It is only loaded while there is something to watch.
enum Task {
    static let label = ProcessInfo.processInfo.environment["TERMINAL_ANIMALS_TASK"] ?? "com.pondnight.animals"
    static let plist = Paths.home.appendingPathComponent("Library/LaunchAgents/\(label).plist")
    static var domain: String { "gui/\(getuid())" }

    static var installed: Bool { exists(plist) }
    static var loaded: Bool { run("/bin/launchctl", ["print", "\(domain)/\(label)"]).status == 0 }

    static func install() throws {
        let content: [String: Any] = [
            "Label": label,
            "ProgramArguments": [Paths.binary.path, "tick"],
            "StartInterval": 60,
            "RunAtLoad": true,   // right at login, before the first window: the battery may have run down meanwhile
            "ProcessType": "Background",
            "LowPriorityIO": true,
        ]
        let data = try PropertyListSerialization.data(fromPropertyList: content, format: .xml, options: 0)
        try FileManager.default.createDirectory(at: plist.deletingLastPathComponent(), withIntermediateDirectories: true)
        if loaded { unload() }
        try data.write(to: plist, options: .atomic)
    }

    static func load() { run("/bin/launchctl", ["bootstrap", domain, plist.path]) }
    static func unload() { run("/bin/launchctl", ["bootout", "\(domain)/\(label)"]) }

    static func remove() {
        if loaded { unload() }
        try? FileManager.default.removeItem(at: plist)
    }

    static func needed(_ state: State, _ config: Config) -> Bool {
        let watching = config.bool("gamemode") || config.bool("pause-hidden") || config.bool("pause-battery")
            || config.num("pause-idle") > 0 || config.num("still-below") > 0
        return state.enabled && (state.mode == "rotate" || watching || now() < state.snoozeUntil)
    }

    static func sync(_ state: State, _ config: Config) {
        guard installed else { return }
        let want = needed(state, config), have = loaded
        if want && !have { load() } else if !want && have { unload() }
    }
}
