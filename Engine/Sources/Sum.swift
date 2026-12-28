import Foundation

/// A sum at the end of what was typed: 25*4, or (3+4)/2=.
public struct Sum: Equatable {
    public var typed: String, result: String
    /// It ends in =, so the result goes after it and not in its place.
    public var isAsked: Bool

    private static let signs = Set("0123456789.,+-*x\u{D7}/\u{F7}()% =")

    public static func last(in text: String) -> Sum? {
        guard let end = text.last, end.isNumber || ")%=".contains(end) else { return nil }
        var i = text.endIndex, room = 60
        while i > text.startIndex, room > 0, signs.contains(Character(text[text.index(before: i)].lowercased())) { i = text.index(before: i); room -= 1 }
        // the longest end of it that is a sum
        while i < text.endIndex {
            let c = text[i], before = i > text.startIndex ? text[text.index(before: i)] : " "
            if c.isNumber || c == "(", !before.isLetter, !before.isNumber, !".,+-*/\u{D7}\u{F7}%)".contains(before), let s = read(String(text[i...])) { return s }
            i = text.index(after: i)
        }
        return nil
    }

    private static func read(_ typed: String) -> Sum? {
        var body = typed.lowercased().replacingOccurrences(of: "\u{D7}", with: "*").replacingOccurrences(of: "x", with: "*").replacingOccurrences(of: "\u{F7}", with: "/")
        let asked = body.hasSuffix("=")
        if asked { body.removeLast() }
        guard !body.contains("=") else { return nil }
        body = body.trimmingCharacters(in: .whitespaces)
        let signs = body.filter { "+-*/".contains($0) }
        guard !signs.isEmpty || body.contains("%") && asked else { return nil }
        if !asked, !body.contains(" "), !body.contains("(") {
            // 29/12/2026, 010-123-456, 24/7 and 7-8 aren't sums
            let kinds = Set(signs)
            if signs.count > 1, kinds == ["/"] || kinds == ["-"] { return nil }
            if signs.count == 1, kinds == ["/"] || kinds == ["-"], body.split(whereSeparator: { "/-".contains($0) }).allSatisfy({ (Int($0) ?? 99) <= 31 }) { return nil }
        }
        var r = Reader(Array(body))
        guard let v = r.all(), v.isFinite, abs(v) < 1e12 else { return nil }
        return Sum(typed: typed, result: write(v), isAsked: asked)
    }

    static func write(_ v: Double) -> String {
        if v.rounded() == v { return String(Int64(v)) }
        var s = String(format: "%.6f", v)
        while s.hasSuffix("0") { s.removeLast() }
        if s.hasSuffix(".") { s.removeLast() }
        return s == "-0" ? "0" : s
    }

    private struct Reader {
        let c: [Character]; var i = 0
        init(_ c: [Character]) { self.c = c }

        mutating func skip() { while i < c.count, c[i] == " " { i += 1 } }
        mutating func all() -> Double? { guard let v = plus() else { return nil }; skip(); return i == c.count ? v : nil }

        mutating func plus() -> Double? {
            guard var v = times()?.value else { return nil }
            while true {
                skip()
                guard i < c.count, c[i] == "+" || c[i] == "-" else { return v }
                let sign: Double = c[i] == "+" ? 1 : -1; i += 1
                guard let t = times() else { return nil }
                // 200+10% is 220, as on a calculator
                v += sign * (t.isShare ? v * t.value : t.value)
            }
        }
        mutating func times() -> (value: Double, isShare: Bool)? {
            guard var v = one() else { return nil }
            while true {
                skip()
                guard i < c.count, c[i] == "*" || c[i] == "/" else { return v }
                let isTimes = c[i] == "*"; i += 1
                guard let t = one(), isTimes || t.value != 0 else { return nil }
                v = (isTimes ? v.value * t.value : v.value / t.value, false)
            }
        }
        mutating func one() -> (value: Double, isShare: Bool)? {
            skip()
            guard i < c.count else { return nil }
            var v: Double
            if c[i] == "-" { i += 1; guard let t = one() else { return nil }; return (-t.value, t.isShare) }
            if c[i] == "(" {
                i += 1
                guard let t = plus() else { return nil }
                skip()
                guard i < c.count, c[i] == ")" else { return nil }
                i += 1; v = t
            } else {
                var s = ""
                while i < c.count, c[i].isNumber || ".,".contains(c[i]) { s.append(c[i]); i += 1 }
                let parts = s.split(separator: ",", omittingEmptySubsequences: false)
                // 1,000 but not 1,5
                guard parts.count == 1 || parts.dropFirst().allSatisfy({ $0.prefix { $0 != "." }.count == 3 }) else { return nil }
                s = parts.joined()
                // a number that begins with 0 is a telephone's
                if s.count > 1, s.first == "0", s.dropFirst().first != "." { return nil }
                guard s.first?.isNumber == true, s.last?.isNumber == true, let n = Double(s) else { return nil }
                v = n
            }
            if i < c.count, c[i] == "%" { i += 1; return (v / 100, true) }
            return (v, false)
        }
    }
}
