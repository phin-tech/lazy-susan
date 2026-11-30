import Foundation

let usage = """
  usage: lazysusan agent
         lazysusan omniwm <command>

  agent
      Print a Skill that tells an AI agent what Lazy Susan does and how to change it.

  omniwm commands:

    install [--for lazysusan|leaderkey] [--key m] [--under keys] [--config file] [--replace]
        Add the OmniWM keys to a launcher's config. --under o puts them inside the group on "o".
        The old config is copied to config.json.backup.
    group [--for lazysusan|leaderkey] [--key m]
        Print the group instead.
    windows | bring | workspaces
        Print items for a Lazy Susan dynamic group.
    rename [name]
        Rename the current workspace; an empty name restores its number. With no argument, ask.
    run <omniwmctl arguments>
        Run omniwmctl, succeeding when there was nothing to change.

  OMNIWMCTL overrides where omniwmctl is looked for.
  """

/// Runs a program and collects what it prints. Gives up after `timeout` seconds.
func execute(_ path: String, _ arguments: [String], timeout: TimeInterval?) throws -> CommandResult {
  let task = Process()
  let output = Pipe()
  let errors = Pipe()
  task.executableURL = URL(fileURLWithPath: path)
  task.arguments = arguments
  task.standardOutput = output
  task.standardError = errors
  try task.run()

  var timer: DispatchWorkItem?
  if let timeout = timeout {
    let work = DispatchWorkItem { task.terminate() }
    DispatchQueue.global().asyncAfter(deadline: .now() + timeout, execute: work)
    timer = work
  }
  // Read both while it runs, so a large output can't fill a pipe and stall it.
  var errorData = Data()
  let reading = DispatchGroup()
  DispatchQueue.global().async(group: reading) {
    errorData = errors.fileHandleForReading.readDataToEndOfFile()
  }
  let outputData = output.fileHandleForReading.readDataToEndOfFile()
  reading.wait()
  task.waitUntilExit()
  timer?.cancel()
  return CommandResult(
    status: task.terminationStatus, output: String(decoding: outputData, as: UTF8.self),
    errors: String(decoding: errorData, as: UTF8.self))
}

func controlPath() throws -> String {
  // Launchers run commands with a short PATH, so look in the usual places.
  let candidates = [
    ProcessInfo.processInfo.environment["OMNIWMCTL"],
    "/opt/homebrew/bin/omniwmctl", "/usr/local/bin/omniwmctl",
    "/Applications/OmniWM.app/Contents/MacOS/omniwmctl",
  ]
  guard
    let path = candidates.compactMap({ $0 }).first(where: {
      FileManager.default.isExecutableFile(atPath: $0)
    })
  else { throw CLIError("omniwmctl not found. Install OmniWM, or set OMNIWMCTL.") }
  return path
}

/// Asks for a workspace name, for launchers without `{input}`. Nil if cancelled.
func askForName() throws -> String? {
  let script =
    "text returned of (display dialog \"Name for this workspace (empty restores its number)\" "
    + "default answer \"\" with title \"OmniWM\")"
  let result = try execute("/usr/bin/osascript", ["-e", script], timeout: nil)
  if result.status != 0 {
    if result.errors.contains("-128") { return nil }  // Cancel
    throw CLIError(result.errors.trimmingCharacters(in: .whitespacesAndNewlines))
  }
  return result.output.trimmingCharacters(in: .newlines)
}

func printJSON(_ value: Any) throws {
  let data = try JSONSerialization.data(
    withJSONObject: value, options: [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes])
  print(String(decoding: data, as: UTF8.self))
}

func runCLI(_ arguments: [String]) throws {
  if arguments.isEmpty || ["-h", "--help", "help"].contains(arguments[0]) {
    print(usage)
    return
  }
  if arguments == ["agent"] {
    print(AgentSkill.markdown)
    return
  }
  guard arguments.count > 1, arguments[0] == "omniwm" else { throw CLIError(usage) }
  let command = arguments[1]
  var rest = Array(arguments.dropFirst(2))

  let omniwm = OmniWM(
    control: { try execute(try controlPath(), $0, timeout: 2) },
    tool: Bundle.main.executableURL?.path ?? CommandLine.arguments[0])

  switch command {
  case "windows": try printJSON(try omniwm.windows("navigate"))
  case "bring": try printJSON(try omniwm.windows("summon-right"))
  case "workspaces": try printJSON(try omniwm.workspaces())
  case "run":
    guard !rest.isEmpty else { throw CLIError(usage) }
    try omniwm.run(rest)
  case "rename":
    if rest.isEmpty {
      guard let name = try askForName() else { return }
      try omniwm.rename(to: name)
    } else {
      try omniwm.rename(to: rest.joined(separator: " "))
    }
  case "group", "install":
    var options: [String: String] = [:]
    var replace = false
    let allowed =
      command == "install" ? ["--for", "--key", "--under", "--config"] : ["--for", "--key"]
    while !rest.isEmpty {
      let flag = rest.removeFirst()
      if flag == "--replace" && command == "install" {
        replace = true
      } else if allowed.contains(flag) && !rest.isEmpty {
        options[flag] = rest.removeFirst()
      } else {
        throw CLIError("Unknown or incomplete option \(flag)\n\n\(usage)")
      }
    }
    guard let launcher = Launcher(rawValue: options["--for"] ?? "lazysusan") else {
      throw CLIError("--for takes lazysusan or leaderkey")
    }
    let key = options["--key"] ?? "m"
    guard key.count == 1 else { throw CLIError("--key takes one character") }
    let group = omniwm.group(for: launcher, key: key)
    if command == "group" {
      try printJSON(group)
    } else {
      let path = options["--config"] ?? launcher.configPath
      let parents = (options["--under"] ?? "").map(String.init)
      try ConfigInstaller.install(group, at: path, under: parents, replace: replace)
      print("Added the OmniWM keys to \(path)")
      print("Reload with: open \(launcher.rawValue)://config-reload")
    }
  default:
    throw CLIError(usage)
  }
}

do {
  try runCLI(Array(CommandLine.arguments.dropFirst()))
} catch {
  FileHandle.standardError.write(Data("\(error)\n".utf8))
  exit(1)
}
