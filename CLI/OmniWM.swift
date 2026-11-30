import Foundation

/// A config item, in the format Lazy Susan and Leader Key share. `source` is Lazy Susan's own.
typealias Item = [String: Any]

struct CLIError: Error, CustomStringConvertible {
  let description: String
  init(_ description: String) { self.description = description }
}

/// Which launcher a group is written for. Leader Key has no `source` groups and no `{input}`.
enum Launcher: String, CaseIterable {
  case lazySusan = "lazysusan"
  case leaderKey = "leaderkey"

  var configPath: String {
    let (bundleId, folder) =
      self == .lazySusan
      ? ("tech.phin.LazySusan", "Lazy Susan") : ("com.brnbw.Leader-Key", "Leader Key")
    let custom = UserDefaults(suiteName: bundleId)?.string(forKey: "configDir")
    let support = FileManager.default.urls(
      for: .applicationSupportDirectory, in: .userDomainMask)[0]
    let directory = custom ?? support.appendingPathComponent(folder).path
    return (directory as NSString).appendingPathComponent("config.json")
  }
}

/// Quotes a word for sh, zsh, bash and fish, leaving plain words alone.
func shellQuote(_ word: String) -> String {
  let plain = CharacterSet(
    charactersIn: "abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789_-./=,:@")
  if !word.isEmpty, word.unicodeScalars.allSatisfy(plain.contains) { return word }
  return "'" + word.replacingOccurrences(of: "'", with: "'\\''") + "'"
}

/// What `omniwmctl` printed, and how it exited.
struct CommandResult {
  var status: Int32
  var output: String
  var errors: String = ""
}

struct OmniWM {
  /// Runs `omniwmctl` with these arguments.
  var control: ([String]) throws -> CommandResult
  /// The absolute path of this tool, written into the items it makes.
  var tool: String

  /// Runs omniwmctl. It fails when there's nothing to do, such as going to the workspace you're
  /// on; launchers show an alert for any failure, so that one counts as success.
  @discardableResult
  func run(_ arguments: [String]) throws -> String {
    let result = try control(arguments)
    let output = result.output.trimmingCharacters(in: .whitespacesAndNewlines)
    if result.status != 0 && output != "ignored: no_change" {
      let errors = result.errors.trimmingCharacters(in: .whitespacesAndNewlines)
      let message = errors.isEmpty ? output : errors
      throw CLIError(message.isEmpty ? "omniwmctl failed" : message)
    }
    return result.output
  }

  private func query(_ name: String) throws -> [Item] {
    let output = try run(["query", name, "--format", "json"])
    guard
      let root = try? JSONSerialization.jsonObject(with: Data(output.utf8)) as? Item,
      let result = root["result"] as? Item,
      let payload = result["payload"] as? Item,
      let rows = payload[name] as? [Item]
    else { throw CLIError("omniwmctl didn't return any \(name)") }
    return rows
  }

  /// A command line that runs this tool.
  private func invocation(_ arguments: [String]) -> String {
    // Always double-quoted: the path inside the app bundle has a space in it.
    (["\"\(tool)\"", "omniwm"] + arguments.map(shellQuote)).joined(separator: " ")
  }

  private func command(_ label: String, _ arguments: [String], key: String? = nil) -> Item {
    var item: Item = [
      "type": "command", "label": label, "value": invocation(["run"] + arguments),
    ]
    if let key = key { item["key"] = key }
    return item
  }

  // MARK: - Live lists

  /// One item per window, most recently used first and the current one last. `verb` is the
  /// `omniwmctl window` action: `navigate` or `summon-right`.
  func windows(_ verb: String) throws -> [Item] {
    // The offset keeps equal ranks in OmniWM's order.
    func rank(_ row: (offset: Int, element: Item)) -> (Int, Int, Int) {
      (
        row.element["isFocused"] as? Bool == true ? 1 : 0,
        row.element["focusRank"] as? Int ?? 1_000_000, row.offset
      )
    }
    return try query("windows").enumerated()
      .sorted { rank($0) < rank($1) }
      .compactMap { _, window in
        guard let id = window["id"] as? String else { return nil }
        let app = (window["app"] as? Item)?["name"] as? String ?? "Window"
        let title = window["title"] as? String ?? ""
        let label = title.isEmpty || title == app ? app : "\(app): \(title)"
        return command(String(label.prefix(60)), ["window", verb, id])
      }
  }

  func workspaces() throws -> [Item] {
    try query("workspaces").compactMap { workspace in
      guard let name = workspace["rawName"] as? String else { return nil }
      let shown = workspace["displayName"] as? String ?? name
      let current = workspace["isCurrent"] as? Bool == true
      return command(
        current ? "\(shown) (current)" : shown, ["workspace", "focus-name", name],
        key: name.count == 1 ? name : nil)
    }
  }

  /// Renames the current workspace. An empty name puts its number back.
  func rename(to name: String) throws {
    let current = try query("workspaces").first { $0["isCurrent"] as? Bool == true }
    guard let raw = current?["rawName"] as? String else {
      throw CLIError("OmniWM didn't report a current workspace")
    }
    try run(["workspace", "rename", raw, name.trimmingCharacters(in: .whitespacesAndNewlines)])
  }

  // MARK: - The key group

  /// The OmniWM group. Leader Key gets OmniWM's window picker, fixed workspace keys and a
  /// dialog for renaming, in place of what only Lazy Susan can do.
  func group(for launcher: Launcher, key: String) -> Item {
    func action(_ key: String, _ label: String, _ words: String) -> Item {
      command(label, ["command"] + words.split(separator: " ").map(String.init), key: key)
    }
    func folder(_ key: String, _ label: String, _ actions: [Item]) -> Item {
      ["key": key, "type": "group", "label": label, "actions": actions]
    }
    func live(_ key: String, _ label: String, _ list: String) -> Item {
      var item = folder(key, label, [])
      item["source"] = invocation([list])
      return item
    }
    func directions(_ verb: String) -> [Item] {
      [("h", "left"), ("j", "down"), ("k", "up"), ("l", "right")].map { key, direction in
        let label = verb == "focus" ? "Focus \(direction)" : direction.capitalized
        return action(key, label, "\(verb) \(direction)")
      }
    }

    var lists: [Item]
    if launcher == .lazySusan {
      lists = [
        live("w", "Windows", "windows"),
        live("b", "Bring window here", "bring"),
        live("g", "Go to workspace", "workspaces"),
        [
          "key": "r", "type": "command", "label": "Rename workspace",
          "value": invocation(["rename"]) + " {input}",
        ],
      ]
    } else {
      lists = [
        action("w", "Windows", "open-command-palette windows"),
        folder(
          "g", "Go to workspace",
          (1...9).map { command("Workspace \($0)", ["command", "switch-workspace", "\($0)"], key: "\($0)") }
        ),
        [
          "key": "r", "type": "command", "label": "Rename workspace",
          "value": invocation(["rename"]),
        ],
      ]
    }

    let scratchpads =
      (1...5).map { action("\($0)", "Show / hide \($0)", "scratchpad toggle \($0)") } + [
        folder(
          "a", "Add / remove window",
          (1...5).map { action("\($0)", "Scratchpad \($0)", "scratchpad assign \($0)") })
      ]
    let palettes = [
      ("c", "commands"), ("w", "windows"), ("m", "menu"), ("a", "applications"), ("f", "files"),
      ("v", "clipboard"),
    ].map { key, mode in action(key, mode.capitalized, "open-command-palette \(mode)") }

    let actions =
      [action("q", "Quake terminal", "toggle-quake-terminal")] + lists
      + [folder("s", "Scratchpads", scratchpads), folder("p", "Command palette", palettes)]
      + directions("focus")
      + [
        folder("v", "Move window", directions("move")),
        action("f", "Fullscreen", "toggle-fullscreen"),
        action("n", "Native fullscreen", "toggle-native-fullscreen"),
        action("t", "Tabbed column", "toggle-column-tabbed"),
        action("u", "Float / tile window", "toggle-focused-window-floating"),
        action("x", "Close window", "close-focused-window"),
        action("o", "Overview", "toggle-overview"),
        action("z", "Switch layout", "toggle-workspace-layout"),
        action("e", "Balance sizes", "balance-sizes"),
        action("c", "Center column", "center-column"),
        action("i", "System stats", "toggle-system-stats"),
        action("d", "Workspace bar", "toggle-workspace-bar"),
        action(",", "Settings", "open-settings"),
      ]
    return folder(key, "OmniWM", actions)
  }
}
