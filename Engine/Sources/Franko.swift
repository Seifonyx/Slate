import Foundation

enum Franko {
    /// How a word sounds, so that 7aga, haga and 7agaa are one. tools/build_lexicon.py has the same rules: change both.
    static func skeleton(_ lower: String) -> String {
        var s = lower
        for (a, b) in [("3'", "8"), ("sh", "$"), ("ch", "$"), ("kh", "5"), ("gh", "8"), ("4", "$"), ("7", "h"), ("6", "t"), ("9", "s"),
                       ("2", ""), ("'", ""), ("e", "i"), ("y", "i"), ("u", "o")] {
            s = s.replacingOccurrences(of: a, with: b)
        }
        var out = [Character]()
        for c in s where out.last != c { out.append(c) }
        if out.count > 2, out[out.count - 1] == "h", "aio".contains(out[out.count - 2]) { out.removeLast() }
        return String(out)
    }

    /// The numbers that are letters in Franko.
    static let digits: Set<Character> = ["2", "3", "4", "5", "6", "7", "8", "9"]
}
