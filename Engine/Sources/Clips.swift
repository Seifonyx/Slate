import Foundation

/// What was copied, newest first. In one file on the phone and nowhere else.
public final class Clips {
    public struct Clip: Codable, Equatable { public var text: String, at: Date, pinned = false }
    public private(set) var all = [Clip]()
    private let url: URL?
    /// The file is there but closed, because the phone is locked: writing now would lose what is in it.
    private var isShut = false
    static let most = 50, longest = 20_000, days = 7.0

    public init(url: URL?) {
        self.url = url
        read()
    }

    private func read() {
        isShut = false
        if let url, FileManager.default.fileExists(atPath: url.path) {
            guard let d = try? Data(contentsOf: url) else { isShut = true; return }
            if let c = try? JSONDecoder().decode([Clip].self, from: d) { all = c + all.filter { n in !c.contains { $0.text == n.text } } }
        }
        tidy(now: Date())
    }

    /// The keyboard opens: old ones go, and a file that couldn't be read is tried again.
    public func wake() { if isShut { read() } else { tidy(now: Date()) } }

    /// Pinned ones first, as the list shows them.
    public var listed: [Clip] { all.filter(\.pinned) + all.filter { !$0.pinned } }

    @discardableResult public func add(_ text: String, now: Date = Date()) -> Bool {
        guard text.contains(where: { !$0.isWhitespace }), text.count <= Self.longest else { return false }
        let old = all.first { $0.text == text }
        all.removeAll { $0.text == text }
        all.insert(Clip(text: text, at: now, pinned: old?.pinned ?? false), at: 0)
        tidy(now: now); save()
        return true
    }

    public func pin(_ text: String) {
        guard let i = all.firstIndex(where: { $0.text == text }) else { return }
        all[i].pinned.toggle(); save()
    }

    public func remove(_ text: String) { all.removeAll { $0.text == text }; save() }

    /// Everything that isn't pinned.
    public func clear() { all.removeAll { !$0.pinned }; save() }

    public enum Kind { case text, link, code, mail, phone }

    public static func kind(_ text: String) -> Kind {
        let t = text.trimmingCharacters(in: .whitespacesAndNewlines), low = t.lowercased()
        if code(in: t) != nil { return .code }
        if low.contains("http://") || low.contains("https://") || low.contains("www.") { return .link }
        if !t.contains(where: \.isWhitespace) {
            if low.range(of: #"^[^@\s]+@[^@\s]+\.[a-z]{2,}$"#, options: .regularExpression) != nil { return .mail }
            if low.range(of: #"^([a-z0-9-]+\.)+[a-z]{2,}(/\S*)?$"#, options: .regularExpression) != nil { return .link }
        }
        let digits = t.filter(\.isNumber).count
        if (9...15).contains(digits), t.allSatisfy({ $0.isNumber || "+-() ".contains($0) }) { return .phone }
        return .text
    }

    /// The code itself: the whole text, or the number in a message that speaks of one.
    public static func code(in text: String) -> String? {
        let t = text.trimmingCharacters(in: .whitespacesAndNewlines)
        if isCode(t) { return t }
        guard t.count < 400, t.lowercased().range(of: #"\b(code|otp|pin|passcode|verification)\b|\x{0643}\x{0648}\x{062F}|\x{0631}\x{0645}\x{0632}"#, options: .regularExpression) != nil else { return nil }
        let n = t.split { !$0.isNumber }.filter { (4...8).contains($0.count) }
        return n.count == 1 ? String(n[0]) : nil
    }

    /// Every word asked for is in it.
    public func find(_ asked: String) -> [Clip] {
        let parts = asked.lowercased().split(separator: " ")
        return parts.isEmpty ? listed : listed.filter { c in let low = c.text.lowercased(); return parts.allSatisfy { low.contains($0) } }
    }

    /// A code from a message: gone after ten minutes.
    static func isCode(_ text: String) -> Bool {
        let t = text.trimmingCharacters(in: .whitespacesAndNewlines)
        return (4...8).contains(t.count) && t.allSatisfy(\.isNumber)
    }

    public func tidy(now: Date) {
        var room = Self.most
        let kept = all.filter { c in
            if c.pinned { return true }
            if now.timeIntervalSince(c.at) > (Self.isCode(c.text) ? 600 : Self.days * 86400) { return false }
            room -= 1
            return room >= 0
        }
        if kept != all { all = kept; save() }
    }

    private func save() {
        guard !isShut, let url, let d = try? JSONEncoder().encode(all) else { return }
        #if os(Linux)
        try? d.write(to: url, options: .atomic)
        #else
        try? d.write(to: url, options: [.atomic, .completeFileProtection])
        #endif
    }
}
