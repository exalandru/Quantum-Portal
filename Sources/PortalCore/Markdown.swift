import Foundation

/// Block structure of a GitHub release body (decision D-e). Inline styling is left to `MarkdownInline`.
public struct MarkdownListItem: Equatable, Sendable {
    public var ordered: Bool
    public var number: Int?
    public var text: String
    /// One nesting level; deeper levels are flattened into it.
    public var children: [MarkdownListItem]
    public init(ordered: Bool, number: Int? = nil, text: String, children: [MarkdownListItem] = []) {
        self.ordered = ordered; self.number = number; self.text = text; self.children = children
    }
}

public enum MarkdownBlock: Equatable, Sendable {
    case heading(level: Int, text: String)     // 1...3 (deeper headings are shown as level 3)
    case paragraph(String)
    case list([MarkdownListItem])
    case code(language: String?, text: String)
    case quote(String)
    case rule
}

public enum MarkdownParser {
    public static func parse(_ source: String) -> [MarkdownBlock] {
        let lines = source.replacingOccurrences(of: "\r\n", with: "\n").replacingOccurrences(of: "\r", with: "\n")
            .split(separator: "\n", omittingEmptySubsequences: false).map(String.init)
        var blocks: [MarkdownBlock] = []
        var i = 0
        while i < lines.count {
            let line = lines[i]
            let trimmed = line.trimmingCharacters(in: .whitespaces)
            if trimmed.isEmpty { i += 1; continue }

            if let fence = fenceMarker(trimmed) {
                let language = String(trimmed.dropFirst(fence.count)).trimmingCharacters(in: .whitespaces)
                var body: [String] = []
                i += 1
                while i < lines.count, !lines[i].trimmingCharacters(in: .whitespaces).hasPrefix(fence) {
                    body.append(lines[i]); i += 1
                }
                i += 1   // closing fence (or end of input)
                blocks.append(.code(language: language.isEmpty ? nil : language, text: body.joined(separator: "\n")))
                continue
            }
            if let h = heading(trimmed) { blocks.append(h); i += 1; continue }
            if isRule(trimmed) { blocks.append(.rule); i += 1; continue }
            if trimmed.hasPrefix(">") {
                var quoted: [String] = []
                while i < lines.count {
                    let t = lines[i].trimmingCharacters(in: .whitespaces)
                    guard t.hasPrefix(">") else { break }
                    var rest = String(t.dropFirst())
                    if rest.hasPrefix(" ") { rest.removeFirst() }
                    quoted.append(rest); i += 1
                }
                blocks.append(.quote(quoted.joined(separator: "\n")))
                continue
            }
            if marker(line) != nil {
                var items: [MarkdownListItem] = []
                while i < lines.count {
                    let l = lines[i]
                    if let m = marker(l) {
                        let item = MarkdownListItem(ordered: m.ordered, number: m.number, text: m.text)
                        if m.indent >= 2, !items.isEmpty { items[items.count - 1].children.append(item) }
                        else { items.append(item) }
                        i += 1
                    } else if !l.trimmingCharacters(in: .whitespaces).isEmpty, l.hasPrefix(" "), !items.isEmpty,
                              !startsBlock(l.trimmingCharacters(in: .whitespaces)) {
                        // continuation of the last item
                        let extra = l.trimmingCharacters(in: .whitespaces)
                        if items[items.count - 1].children.isEmpty { items[items.count - 1].text += "\n" + extra }
                        else { items[items.count - 1].children[items[items.count - 1].children.count - 1].text += "\n" + extra }
                        i += 1
                    } else { break }
                }
                blocks.append(.list(items))
                continue
            }
            var para: [String] = [trimmed]
            i += 1
            while i < lines.count {
                let t = lines[i].trimmingCharacters(in: .whitespaces)
                if t.isEmpty || startsBlock(t) || marker(lines[i]) != nil { break }
                para.append(t); i += 1
            }
            blocks.append(.paragraph(para.joined(separator: "\n")))
        }
        return blocks
    }

    // MARK: line classes

    static func fenceMarker(_ t: String) -> String? {
        for f in ["```", "~~~"] where t.hasPrefix(f) { return f }
        return nil
    }

    static func heading(_ t: String) -> MarkdownBlock? {
        var n = 0
        for c in t { if c == "#" { n += 1 } else { break } }
        guard (1...6).contains(n), t.count > n, t[t.index(t.startIndex, offsetBy: n)] == " " else { return nil }
        var text = String(t.dropFirst(n)).trimmingCharacters(in: .whitespaces)
        while text.hasSuffix("#") { text.removeLast() }   // closing sequence
        return .heading(level: min(n, 3), text: text.trimmingCharacters(in: .whitespaces))
    }

    static func isRule(_ t: String) -> Bool {
        let s = t.filter { !$0.isWhitespace }
        guard s.count >= 3, let f = s.first, "-*_".contains(f) else { return false }
        return s.allSatisfy { $0 == f }
    }

    /// `-`, `*`, `+` or `1.` / `1)` followed by a space.
    static func marker(_ line: String) -> (indent: Int, ordered: Bool, number: Int?, text: String)? {
        let indent = line.prefix { $0 == " " || $0 == "\t" }.reduce(0) { $0 + ($1 == "\t" ? 4 : 1) }
        let t = line.trimmingCharacters(in: .whitespaces)
        if isRule(t) { return nil }
        if let f = t.first, "-*+".contains(f), t.dropFirst().first == " " {
            return (indent, false, nil, String(t.dropFirst(2)).trimmingCharacters(in: .whitespaces))
        }
        let digits = t.prefix { $0.isASCII && $0.isNumber }
        if !digits.isEmpty, digits.count <= 9, t.count > digits.count + 1 {
            let after = t[t.index(t.startIndex, offsetBy: digits.count)...]
            if (after.first == "." || after.first == ")"), after.dropFirst().first == " " {
                return (indent, true, Int(digits), String(after.dropFirst(2)).trimmingCharacters(in: .whitespaces))
            }
        }
        return nil
    }

    static func startsBlock(_ t: String) -> Bool {
        fenceMarker(t) != nil || heading(t) != nil || isRule(t) || t.hasPrefix(">")
    }
}

public enum MarkdownInline {
    /// Bold, italic, code and links; line breaks are kept. Only http(s) and mailto links stay clickable.
    public static func attributed(_ text: String) -> AttributedString {
        var out = (try? AttributedString(markdown: text, options: .init(interpretedSyntax: .inlineOnlyPreservingWhitespace)))
            ?? AttributedString(text)
        for run in out.runs {
            guard let link = run.link else { continue }
            if !["http", "https", "mailto"].contains(link.scheme?.lowercased() ?? "") { out[run.range].link = nil }
        }
        return out
    }
}
