// animals: one small program for the whole setup. Built on your Mac by the installer from the
// Swift files in src/ (no ready-made binary is shipped).
//
//   animals <command>            the animals and their settings (see `animals help`)
//   animals tick                 started every minute by the background task
//   animals statusline           Claude Code's status line (reads its JSON on stdin)
//   animals notify               Claude Code hook: notification when Claude is done / asks
//   animals claude-settings install [--no-notify] | remove
import Foundation

let arguments = Array(CommandLine.arguments.dropFirst())
let command = (arguments.first ?? "status").lowercased()
let argument = arguments.count > 1 ? arguments[1] : ""
let rest = Array(arguments.dropFirst(2))

do {
    switch command {
    case "statusline": try Claude.statusLine()
    case "notify": Claude.notify()
    case "claude-settings": try Claude.mergeSettings(mode: argument, withNotify: !arguments.contains("--no-notify"))
    default: try animals()
    }
} catch {
    if command == "tick" || !(error is Failure) { logError(command, "\(error)") }   // a typo is no log entry
    FileHandle.standardError.write("animals: \(error)\n".data(using: .utf8)!)
    exit(1)
}

func animals() throws {
    let state = State.load()
    let config = Config.load()
    switch command {
    case "status": statusLines(state, config).forEach { print($0) }
    case "on": try switchTo(state, config) { _ in }
    case "off":
        let off = try saved(try apply(state.with { $0.enabled = false; $0.autoPaused = false; $0.snoozeUntil = 0 }, config), config)
        Task.sync(off, config)
        print("animals: off (no shader, no background task, no cost). 'animals on' brings them back.")
    case "rotate": try switchTo(state, config) { $0.mode = "rotate" }
    case "next": try switchTo(state, config) { $0.animal = nextAnimal(state, config) }
    case "tick":
        let after = try tick(state, config, watch: true)
        if state.pauseReason == "snooze" && after.pauseReason != "snooze" { Task.sync(after, config) }   // last: this may stop the task
    case "config": config.listing.forEach { print($0) }
    case "help", "-h", "--help": print(helpText)
    case "version": print("Pond Night Terminal \(version) for macOS  (https://github.com/\(repo))")
    case "doctor": doctor(state, config)
    case "prompt-refresh": updatePromptConfig(config)   // from shell.zsh when starship.toml changed
    case "snooze": try commandSnooze(state, config, argument: argument.lowercased())
    case "preset": try commandPreset(state, config, name: argument.lowercased())
    case "set": try commandSet(state, config, name: argument.lowercased(), value: rest.joined(separator: ","))
    case "gamemode": try commandSet(state, config, name: "gamemode", value: argument.isEmpty ? "on" : argument)
    case "reset": try commandReset(state, config, name: argument.lowercased())
    case "update": try Setup.update(force: argument == "force")
    case "install": try Setup.install(state, config)
    case "uninstall": try Setup.uninstall()
    default:
        let name = command == "jelly" ? "jellyfish" : command
        guard let index = animalNames.firstIndex(of: name) else {
            print("unknown: \(command)")
            statusLines(state, config).forEach { print($0) }
            return
        }
        try switchTo(state, config) { $0.mode = "fixed"; $0.animal = index }
    }
}
