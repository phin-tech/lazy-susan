import XCTest

@testable import LazySusan

final class AgentSkillTests: XCTestCase {
  func testStartsWithSkillFrontMatter() {
    XCTAssertTrue(AgentSkill.markdown.hasPrefix("---\nname: lazy-susan\ndescription: "))
  }

  /// The copy in the repo, for reading or installing without the app.
  func testRepositoryCopyIsCurrent() throws {
    let copy = URL(fileURLWithPath: #filePath)
      .deletingLastPathComponent().deletingLastPathComponent()
      .appendingPathComponent("skills/lazy-susan/SKILL.md")
    XCTAssertEqual(
      try String(contentsOf: copy, encoding: .utf8), AgentSkill.markdown + "\n",
      "Regenerate it: lazysusan agent > skills/lazy-susan/SKILL.md")
  }

  /// The example an agent will copy has to load.
  func testExampleConfigLoadsWithoutErrors() throws {
    let example = try XCTUnwrap(
      AgentSkill.markdown.components(separatedBy: "```json\n").dropFirst().first?
        .components(separatedBy: "```").first)
    let root = try JSONDecoder().decode(Group.self, from: Data(example.utf8))
    XCTAssertTrue(ConfigValidator.validate(group: root).isEmpty)
  }

  func testNamesOnlyURLsTheAppHandles() {
    for name in ["config-reload", "config-reveal", "settings", "about", "activate", "hide", "reset"] {
      XCTAssertTrue(AgentSkill.markdown.contains(name), name)
      XCTAssertNotEqual(URLSchemeHandler.parse(URL(string: "lazysusan://\(name)")!), .show, name)
    }
  }
}
