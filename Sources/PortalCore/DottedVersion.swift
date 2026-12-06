import Foundation

/// A numeric dotted version (`1.10.0`). Trailing zero components do not matter: `1.0 == 1.0.0`.
public struct DottedVersion: Sendable, Hashable, Comparable, CustomStringConvertible {
    public let components: [Int]
    public let description: String

    /// nil unless the string is 1…6 components of plain decimal digits separated by dots.
    public init?(_ string: String) {
        let parts = string.split(separator: ".", omittingEmptySubsequences: false)
        guard (1...6).contains(parts.count) else { return nil }
        var numbers: [Int] = []
        for part in parts {
            guard !part.isEmpty, part.utf8.allSatisfy({ $0 >= 0x30 && $0 <= 0x39 }), let n = Int(part) else { return nil }
            numbers.append(n)
        }
        self.components = numbers
        self.description = string
    }

    private var trimmed: [Int] {
        var c = components
        while c.count > 1, c.last == 0 { c.removeLast() }
        return c
    }

    public static func == (a: DottedVersion, b: DottedVersion) -> Bool { a.trimmed == b.trimmed }
    public func hash(into hasher: inout Hasher) { hasher.combine(trimmed) }

    public static func < (a: DottedVersion, b: DottedVersion) -> Bool {
        let x = a.trimmed, y = b.trimmed
        for i in 0..<max(x.count, y.count) {
            let p = i < x.count ? x[i] : 0, q = i < y.count ? y[i] : 0
            if p != q { return p < q }
        }
        return false
    }
}
