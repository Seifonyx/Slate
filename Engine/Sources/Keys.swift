import Foundation

public enum Key: Equatable, Hashable {
    case text(String), shift, delete, symbols, letters, space, enter, globe, emoji
}

/// Where every key is. Plain numbers, so that it can be tested without a phone.
public struct Keys {
    public struct Cell: Equatable {
        public var key: Key, row: Int
        /// The room the key has. What is drawn is a little smaller.
        public var x: Double, y: Double, w: Double, h: Double
        public var midX: Double { x + w / 2 }
        public var midY: Double { y + h / 2 }
    }
    public let cells: [Cell], width: Double, height: Double, unit: Double

    static let abc = ["1234567890", "qwertyuiop", "asdfghjkl", "zxcvbnm"]
    static let signs = ["1234567890", "!@#$%^&*()", "-_=+/\\|~<>", ":;\"'?[]\u{A3}"]

    public init(symbols: Bool, width: Double, height: Double, globe: Bool) {
        self.width = width; self.height = height
        let side = 3.0, unit = (width - side * 2) / 10
        self.unit = unit
        // the numbers are a little lower than the letters
        let small = height * 0.175, row = (height - small) / 4
        var cells = [Cell]()
        for (r, letters) in (symbols ? Self.signs : Self.abc).enumerated() {
            let y = r == 0 ? 0 : small + Double(r - 1) * row, h = r == 0 ? small : row
            let n = Double(letters.count)
            var x = side + (r == 3 ? (symbols ? 0 : 1.5 * unit) : (10 - n) / 2 * unit)
            if r == 3, !symbols { cells.append(Cell(key: .shift, row: 3, x: side, y: y, w: 1.5 * unit, h: h)) }
            for c in letters { cells.append(Cell(key: .text(String(c)), row: r, x: x, y: y, w: unit, h: h)); x += unit }
            if r == 3 { cells.append(Cell(key: .delete, row: 3, x: x, y: y, w: side + 10 * unit - x, h: h)) }
        }
        let y = small + 3 * row
        var x = side
        func add(_ k: Key, _ units: Double) { cells.append(Cell(key: k, row: 4, x: x, y: y, w: units * unit, h: row)); x += units * unit }
        add(symbols ? .letters : .symbols, 1.35)
        if globe { add(.globe, 1) }
        add(.emoji, 1.05)
        add(.text(","), 1)
        add(.space, globe ? 2.8 : 3.8)
        add(.text("."), 1)
        add(.enter, 1.8)
        self.cells = cells
    }

    /// The key at or nearest to a point: there are no dead places between keys.
    public func at(_ x: Double, _ y: Double, leaning: [UInt8: Touch] = [:], odds: [UInt8: Float]? = nil) -> Int {
        func far(_ c: Cell) -> Double {
            let dx = max(c.x - x, 0, x - c.x - c.w), dy = max(c.y - y, 0, y - c.y - c.h)
            return dx * dx + dy * dy * 4
        }
        let near = cells.indices.min { far(cells[$0]) < far(cells[$1]) }!
        guard letter(near) != nil, !leaning.isEmpty || odds != nil else { return near }
        // between two keys: the one this finger more likely went for. Close to the middle of a key it is always that key.
        let n = off(near, x, y)
        if abs(n.x) < 0.3, abs(n.y) < 0.3 { return near }
        func score(_ i: Int) -> Float {
            let c = letter(i)!, l = c == 0 ? nil : leaning[c], d = off(i, x, y)
            let dx = (d.x - (l?.x ?? 0)) / 0.27, dy = (d.y - (l?.y ?? 0)) / 0.27
            return -(dx * dx + dy * dy) / 2 + (odds?[c] ?? 0)
        }
        // never further into the next key than a quarter of it
        let could = cells.indices.filter { i in letter(i) != nil && { abs($0.x) < 0.76 && abs($0.y) < 0.76 }(off(i, x, y)) }
        return could.max { score($0) < score($1) } ?? near
    }

    /// The letter on a key; 0 for what ends a word; nil for the rest, which only their own place hits.
    private func letter(_ i: Int) -> UInt8? {
        switch cells[i].key {
        case .space: return 0
        case .text(let s): let c = s.utf8.first!; return c == 46 || c == 44 ? 0 : Brain.place[c] == nil ? nil : c
        default: return nil
        }
    }
    /// How far from the middle of a key, in keys. A wide one has a wide middle.
    private func off(_ i: Int, _ x: Double, _ y: Double) -> Touch {
        let c = cells[i], dx = x - c.midX, room = (c.w - unit) / 2
        return Touch(x: Float((dx > 0 ? max(0, dx - room) : min(0, dx + room)) / unit), y: Float((y - c.midY) / c.h))
    }

    /// The same point as the autocorrect counts: in keys from the middle of q.
    public func touch(_ x: Double, _ y: Double) -> Touch {
        let q = cells.first { $0.row == 1 }!
        let dy = y < q.y ? (y - q.y) / q.y - 0.5 : (y - q.midY) / q.h
        return Touch(x: Float((x - q.midX) / unit), y: Float(dy))
    }

    /// What a key offers when it is held.
    public static func more(_ s: String, upper: Bool) -> [String] {
        let m: [String: String] = ["e": "éèêë", "a": "àâäá", "i": "îïí", "o": "ôöóò", "u": "ùûüú", "c": "ç", "n": "ñ", "s": "ß",
                                   "1": "!", "2": "@", "3": "#", "4": "$", "5": "%", "6": "^", "7": "&", "8": "*", "9": "(", "0": ")",
                                   ".": "?!'\u{2026}:", ",": "'\"-;", "$": "€£¥", "-": "–—•", "\"": "“”«»", "'": "‘’`", "?": "؟¿", "[": "{", "]": "}", "&": "§", "*": "•×",
                                   "=": "≠≈", "\u{A3}": "€$¥", "!": "¡", "%": "‰"]
        return (m[s] ?? "").map { upper && $0 != "ß" ? String($0).uppercased() : String($0) }
    }
}
