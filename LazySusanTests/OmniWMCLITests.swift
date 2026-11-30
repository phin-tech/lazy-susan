import XCTest

@testable import LazySusan

/// The `lazysusan omniwm` tool. Its sources, apart from main.swift, are compiled into the tests.
final class OmniWMCLITests: XCTestCase {
  private let tool = "/Applications/Lazy Susan.app/Contents/Helpers/lazysusan"

  private func omniwm(_ replies: @escaping ([String]) -> CommandResult) -> OmniWM {
    OmniWM(control: { replies($0) }, tool: tool)
  }

  private func payload(_ name: String, _ rows: String) -> CommandResult {
    CommandResult(status: 0, output: "{\"result\":{\"payload\":{\"\(name)\":\(rows)}}}")
  }

  private func decode(_ value: Any) throws -> Data {
    try JSONSerialization.data(withJSONObject: value)
  }

  func testNothingToChangeIsSuccessButOtherFailuresAreNot() throws {
    let unchanged = omniwm { _ in CommandResult(status: 1, output: "ignored: no_change\n") }
    XCTAssertNoThrow(try unchanged.run(["workspace", "focus-name", "1"]))

    let missing = omniwm { _ in CommandResult(status: 1, output: "ignored: not_found\n") }
    XCTAssertThrowsError(try missing.run(["workspace", "focus-name", "x"])) {
      XCTAssertEqual("\($0)", "ignored: not_found")
    }
  }

  func testWindowsAreMostRecentFirstWithTheCurrentOneLast() throws {
    let rows = """
      [{"id":"a","app":{"name":"Zed"},"title":"main.swift","focusRank":0,"isFocused":true},
       {"id":"b","app":{"name":"Mail"},"title":"Mail","focusRank":2},
       {"id":"c","app":{"name":"Brave"},"title":"","focusRank":1}]
      """
    let items = try omniwm { _ in self.payload("windows", rows) }.windows("navigate")

    XCTAssertEqual(items.map { $0["label"] as? String }, ["Brave", "Mail", "Zed: main.swift"])
    XCTAssertEqual(
      items[0]["value"] as? String, "\"\(tool)\" omniwm run window navigate c")
    guard case .success(let parsed) = DynamicSource.parse(try decode(items)) else {
      return XCTFail("Lazy Susan can't read the list")
    }
    XCTAssertEqual(parsed.map { $0.item.key }, ["1", "2", "3"])
  }

  func testRenameUsesTheCurrentWorkspace() throws {
    var calls: [[String]] = []
    let fake = omniwm { arguments in
      calls.append(arguments)
      return self.payload(
        "workspaces", "[{\"rawName\":\"1\"},{\"rawName\":\"2\",\"isCurrent\":true}]")
    }
    try fake.rename(to: " Code ")
    XCTAssertEqual(calls.last, ["workspace", "rename", "2", "Code"])
  }

  func testBothGroupsLoadWithoutKeyConflicts() throws {
    for launcher in Launcher.allCases {
      let group = omniwm { _ in CommandResult(status: 0, output: "") }.group(
        for: launcher, key: "m")
      let root = try JSONDecoder().decode(
        Group.self, from: decode(["type": "group", "actions": [group]]))
      XCTAssertTrue(ConfigValidator.validate(group: root).isEmpty, "\(launcher)")
    }
  }

  func testLeaderKeyGroupUsesOnlyWhatLeaderKeyUnderstands() throws {
    let group = omniwm { _ in CommandResult(status: 0, output: "") }.group(
      for: .leaderKey, key: "m")
    let json = String(decoding: try decode(group), as: UTF8.self)
    XCTAssertFalse(json.contains("\"source\""))
    XCTAssertFalse(json.contains("{input}"))
  }

  func testQuoting() {
    XCTAssertEqual(shellQuote("toggle-quake-terminal"), "toggle-quake-terminal")
    XCTAssertEqual(shellQuote("My Space"), "'My Space'")
    XCTAssertEqual(shellQuote("it's"), "'it'\\''s'")
  }

  func testInstallUpdatesItsOwnGroupAndKeepsAddedKeys() throws {
    let config: Item = [
      "type": "group",
      "actions": [
        [
          "key": "o", "type": "group",
          "actions": [
            [
              "key": "m", "type": "group", "label": "OmniWM",
              "actions": [
                ["key": "q", "type": "command", "value": "old"],
                ["key": "a", "type": "group", "label": "Mine", "actions": [Item]()],
              ],
            ]
          ],
        ] as Item
      ],
    ]
    let group: Item = [
      "key": "m", "type": "group", "label": "OmniWM",
      "actions": [["key": "q", "type": "command", "value": "new"]],
    ]

    let result = try ConfigInstaller.install(group, in: config, under: ["o"], replace: false)
    let outer = try XCTUnwrap((result["actions"] as? [Item])?.first?["actions"] as? [Item])
    let inner = try XCTUnwrap(outer.first?["actions"] as? [Item])
    XCTAssertEqual(inner.map { $0["key"] as? String }, ["q", "a"])
    XCTAssertEqual(inner[0]["value"] as? String, "new")
  }

  func testInstallWontTakeAnotherKeyUnasked() throws {
    let config: Item = [
      "type": "group",
      "actions": [["key": "m", "type": "application", "value": "/Applications/Mail.app"]],
    ]
    let group: Item = ["key": "m", "type": "group", "label": "OmniWM", "actions": [Item]()]

    XCTAssertThrowsError(
      try ConfigInstaller.install(group, in: config, under: [], replace: false))
    XCTAssertThrowsError(
      try ConfigInstaller.install(group, in: config, under: ["z"], replace: true))
    let replaced = try ConfigInstaller.install(group, in: config, under: [], replace: true)
    XCTAssertEqual((replaced["actions"] as? [Item])?.first?["label"] as? String, "OmniWM")
  }
}
