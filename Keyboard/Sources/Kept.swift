import Foundation

/// What stays while iOS throws the keyboard away and makes it anew, which it does at almost every switch: often the next one is
/// there before the last one is gone. With words, copies and emoji of its own, each took the memory twice and wrote over the other's.
final class Kept {
    let folder: URL, owner: Owner, clips: Clips, brain: Brain, book: Emoji?
    private static var one: Kept?
    /// How many keyboards there are at this moment.
    static var boards = 0

    private init?(_ folder: URL) {
        let bundle = Bundle(for: Kept.self)
        guard let path = bundle.path(forResource: "words", ofType: "bin"), let file = WordFile(path: path) else { return nil }
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        self.folder = folder
        owner = Owner(url: folder.appendingPathComponent("words.json"))
        clips = Clips(url: folder.appendingPathComponent("clips.json"))
        brain = Brain(file: file, owner: owner)
        book = bundle.path(forResource: "emoji", ofType: "txt").map(Emoji.init(path:))
    }

    static func get(_ folder: URL) -> Kept? {
        if let k = one, k.folder == folder { return k }
        one = Kept(folder)
        return one
    }
}

/// Proof of how the last one ended, in numbers. iOS ends a keyboard without a word to it, so it is written down while it is open.
struct Diary {
    let store: UserDefaults
    private static var isFirst = true

    /// How often it ended while it was open, and how much memory it had the last time.
    var ends: (times: Int, mb: Int) { (store.integer(forKey: "ends"), store.integer(forKey: "ends at")) }

    /// True if the one before was open when it ended.
    func opened(_ mb: Int) -> Bool {
        let cut = Self.isFirst && store.object(forKey: "open at") != nil
        if cut { store.set(ends.times + 1, forKey: "ends"); store.set(store.integer(forKey: "open at"), forKey: "ends at") }
        Self.isFirst = false
        store.set(mb, forKey: "open at")
        return cut
    }
    func still(_ mb: Int) { if abs(mb - store.integer(forKey: "open at")) > 1 { store.set(mb, forKey: "open at") } }
    /// How long this process has been there, in thousandths of a second.
    static func sinceStart() -> Int {
        var info = kinfo_proc(), size = MemoryLayout<kinfo_proc>.stride, name: [Int32] = [CTL_KERN, KERN_PROC, KERN_PROC_PID, getpid()]
        guard sysctl(&name, 4, &info, &size, nil, 0) == 0 else { return 0 }
        let t = info.kp_proc.p_starttime
        return max(0, Int((Date().timeIntervalSince1970 - Double(t.tv_sec) - Double(t.tv_usec) / 1e6) * 1000))
    }
    func started(_ ms: Int) {
        store.set(store.integer(forKey: "starts") + 1, forKey: "starts")
        store.set(max(ms, store.integer(forKey: "slowest start")), forKey: "slowest start")
    }
    /// iOS made one and never showed it.
    func dropped() { store.set(store.integer(forKey: "dropped") + 1, forKey: "dropped") }
    var starts: String {
        let n = store.integer(forKey: "starts"), s = Double(store.integer(forKey: "slowest start")) / 1000
        return "Started \(n) times by iOS, in \(String(format: "%.1f", s)) s at most, \(store.integer(forKey: "dropped")) not shown."
    }
    func closed() { store.removeObject(forKey: "open at") }
}
