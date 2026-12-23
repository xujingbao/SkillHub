import XCTest
@testable import SkillHubCore

final class SkillHubTests: XCTestCase {
    func testFrontmatterParseInline() {
        let md = """
        ---
        name: my-skill
        description: "Quick helper skill"
        ---

        # Body
        """
        let parsed = FrontmatterParser.parse(content: md, fallbackName: "fallback")
        XCTAssertEqual(parsed.name, "my-skill")
        XCTAssertEqual(parsed.description, "Quick helper skill")
    }

    func testFrontmatterParseMultilineBlock() {
        let md = """
        ---
        name: multi-skill
        description: >-
          First line
          Second line
        ---
        """
        let parsed = FrontmatterParser.parse(content: md, fallbackName: "fallback")
        XCTAssertEqual(parsed.name, "multi-skill")
        XCTAssertEqual(parsed.description, "First line Second line")
    }

    func testFrontmatterValidationErrorsAndWarnings() {
        let missingHeader = "# Just markdown"
        let issues1 = FrontmatterParser.validate(content: missingHeader, expectedSlug: "demo", chinese: false)
        XCTAssertEqual(issues1.count, 1)
        XCTAssertEqual(issues1.first?.severity, .error)

        let mismatched = """
        ---
        name: other-name
        ---
        """
        let issues2 = FrontmatterParser.validate(content: mismatched, expectedSlug: "demo", chinese: false)
        XCTAssertEqual(issues2.count, 2)
        XCTAssertTrue(issues2.allSatisfy { $0.severity == .warning })

        let valid = """
        ---
        name: demo
        description: Works well
        ---
        """
        let issues3 = FrontmatterParser.validate(content: valid, expectedSlug: "demo", chinese: false)
        XCTAssertTrue(issues3.isEmpty)
    }

    func testParseGitHubURL() {
        let shorthand = SkillStore.parseGitHubURL("xujingbao/SkillHub")
        XCTAssertEqual(shorthand?.cloneURL, "https://github.com/xujingbao/SkillHub.git")
        XCTAssertNil(shorthand?.branch)
        XCTAssertNil(shorthand?.subpath)

        let treeURL = SkillStore.parseGitHubURL("https://github.com/org/repo/tree/main/skills/my-skill")
        XCTAssertEqual(treeURL?.cloneURL, "https://github.com/org/repo.git")
        XCTAssertEqual(treeURL?.branch, "main")
        XCTAssertEqual(treeURL?.subpath, "skills/my-skill")

        XCTAssertNil(SkillStore.parseGitHubURL("https://example.com/a/b"))
        XCTAssertNil(SkillStore.parseGitHubURL("not-a-repo"))
    }
}
