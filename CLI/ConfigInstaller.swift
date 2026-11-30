import Foundation

/// Puts a group into a launcher's config.json.
enum ConfigInstaller {
  /// Returns `config` with `group` inside the groups named by `parents` (their keys, from the
  /// top). Missing parents are an error. If an OmniWM group already has the key, its items are
  /// updated and keys you added to it are kept. Anything else on that key needs `replace`.
  static func install(_ group: Item, in config: Item, under parents: [String], replace: Bool)
    throws -> Item
  {
    var config = config
    var actions = config["actions"] as? [Item] ?? []

    if let parent = parents.first {
      guard
        let index = actions.firstIndex(where: {
          $0["key"] as? String == parent && $0["type"] as? String == "group"
        })
      else { throw CLIError("There's no group on the key \"\(parent)\"") }
      actions[index] = try install(
        group, in: actions[index], under: Array(parents.dropFirst()), replace: replace)
    } else if let index = actions.firstIndex(where: {
      $0["key"] as? String == group["key"] as? String
    }) {
      let old = actions[index]
      if old["type"] as? String == "group", old["label"] as? String == group["label"] as? String {
        actions[index] = merge(group, keeping: old)
      } else if replace {
        actions[index] = group
      } else {
        let name = old["label"] as? String ?? old["value"] as? String ?? "something else"
        throw CLIError(
          "The key \"\(group["key"] as? String ?? "")\" is taken by \(name). "
            + "Choose another with --key, or pass --replace.")
      }
    } else {
      actions.append(group)
    }

    config["actions"] = actions
    return config
  }

  private static func merge(_ new: Item, keeping old: Item) -> Item {
    let fresh = new["actions"] as? [Item] ?? []
    let taken = Set(fresh.compactMap { $0["key"] as? String })
    let own = (old["actions"] as? [Item] ?? []).filter {
      !taken.contains($0["key"] as? String ?? "")
    }
    var merged = new
    merged["actions"] = fresh + own
    return merged
  }

  /// Installs into the file at `path`, first copying it to `<path>.backup`.
  static func install(_ group: Item, at path: String, under parents: [String], replace: Bool)
    throws
  {
    let url = URL(fileURLWithPath: path)
    guard let data = try? Data(contentsOf: url) else {
      throw CLIError("No config at \(path). Open the launcher once, or pass --config.")
    }
    guard let config = try JSONSerialization.jsonObject(with: data) as? Item else {
      throw CLIError("\(path) isn't a launcher config")
    }
    let updated = try install(group, in: config, under: parents, replace: replace)
    let output = try JSONSerialization.data(
      withJSONObject: updated, options: [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes])
    try data.write(to: URL(fileURLWithPath: path + ".backup"), options: .atomic)
    // Write through a symlink, as dotfile managers make, instead of replacing it.
    try output.write(to: url.resolvingSymlinksInPath(), options: .atomic)
  }
}
