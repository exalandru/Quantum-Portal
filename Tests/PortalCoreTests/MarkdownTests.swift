import XCTest
@testable import PortalCore

final class MarkdownTests: XCTestCase {
    func testHeadingsAndParagraphs() {
        let b = MarkdownParser.parse("# One\n## Two\n### Three\n#### Four ##\nplain\ntext\n\nnext")
        XCTAssertEqual(b, [.heading(level: 1, text: "One"), .heading(level: 2, text: "Two"), .heading(level: 3, text: "Three"),
                           .heading(level: 3, text: "Four"), .paragraph("plain\ntext"), .paragraph("next")])
        XCTAssertEqual(MarkdownParser.parse("#nospace"), [.paragraph("#nospace")])
    }

    func testNestedListAndOrdered() {
        let b = MarkdownParser.parse("- a\n- b\n  - b1\n  * b2\n- c\n\n1. one\n2. two\n   continued")
        XCTAssertEqual(b, [
            .list([MarkdownListItem(ordered: false, text: "a"),
                   MarkdownListItem(ordered: false, text: "b", children: [MarkdownListItem(ordered: false, text: "b1"),
                                                                           MarkdownListItem(ordered: false, text: "b2")]),
                   MarkdownListItem(ordered: false, text: "c")]),
            .list([MarkdownListItem(ordered: true, number: 1, text: "one"),
                   MarkdownListItem(ordered: true, number: 2, text: "two\ncontinued")]),
        ])
    }

    func testFencedCodeKeepsContentVerbatim() {
        let b = MarkdownParser.parse("before\n```swift\nlet a = 1\n# not a heading\n- not a list\n\nlast\n```\nafter\n~~~\nopen fence")
        XCTAssertEqual(b, [.paragraph("before"), .code(language: "swift", text: "let a = 1\n# not a heading\n- not a list\n\nlast"),
                           .paragraph("after"), .code(language: nil, text: "open fence")])
    }

    func testQuoteRuleAndRuleVersusList() {
        let b = MarkdownParser.parse("> quoted\n> more\n\n---\n\n* * *\n\n- item")
        XCTAssertEqual(b, [.quote("quoted\nmore"), .rule, .rule, .list([MarkdownListItem(ordered: false, text: "item")])])
    }

    func testInlineLinkBoldCodeAndUnsafeLink() {
        let a = MarkdownInline.attributed("**bold** and `code` and [site](https://www.exalandru.com/x) and [bad](javascript:alert(1))")
        let links = a.runs.compactMap(\.link)
        XCTAssertEqual(links.map(\.absoluteString), ["https://www.exalandru.com/x"])
        XCTAssertTrue(a.runs.contains { $0.inlinePresentationIntent?.contains(.stronglyEmphasized) == true })
        XCTAssertTrue(a.runs.contains { $0.inlinePresentationIntent?.contains(.code) == true })
        XCTAssertEqual(String(a.characters), "bold and code and site and bad")
    }

    func testRealQMCReleaseBody() throws {
        let url = URL(fileURLWithPath: #filePath).deletingLastPathComponent().appendingPathComponent("Fixtures/qmc-releases.json")
        let list = try XCTUnwrap(JSONSerialization.jsonObject(with: Data(contentsOf: url)) as? [[String: Any]])
        let body = try XCTUnwrap(list[0]["body"] as? String)
        let blocks = MarkdownParser.parse(body)
        let headings = blocks.compactMap { b -> String? in if case .heading(_, let t) = b { return t }; return nil }
        XCTAssertEqual(Array(headings.prefix(3)), ["Models", "Composing", "Library and player"])
        guard case .paragraph(let intro) = blocks[0] else { return XCTFail("\(blocks[0])") }
        XCTAssertTrue(intro.hasPrefix("The first public release"))
        guard case .list(let items) = blocks[2] else { return XCTFail("\(blocks[2])") }
        XCTAssertEqual(items.count, 5)
        XCTAssertTrue(items[0].text.hasPrefix("**ACE-Step 1.5 XL**"))
        XCTAssertTrue(blocks.count > 6)
        // every block's inline text parses without losing characters of plain words
        for case .list(let l) in blocks { for i in l { XCTAssertFalse(String(MarkdownInline.attributed(i.text).characters).contains("**")) } }
    }
}
