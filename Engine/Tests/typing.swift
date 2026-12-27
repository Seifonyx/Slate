import Foundation

/// A text field for the tests.
final class Paper: Page {
    var before = "", after = ""
    func insert(_ t: String) { before += t }
    func deleteBackward() { if !before.isEmpty { before.removeLast() } }
    func move(by n: Int) {
        if n < 0 { for _ in 0..<min(-n, before.count) { after = String(before.removeLast()) + after } }
        else { for _ in 0..<min(n, after.count) { before.append(after.removeFirst()) } }
    }
}

func typingChecks() {
    var right = 0, wrong = [String]()
    func check(_ what: String, _ got: String, _ want: String) { if got == want { right += 1 } else { wrong.append("\(what): \"\(got)\", not \"\(want)\"") } }
    func fresh(_ field: Field = Field()) -> (Typist, Paper) {
        let t = Typist(brain: brain()), p = Paper(); t.page = p; t.field = field; t.arrived()
        return (t, p)
    }
    func keys(_ t: Typist, _ s: String) { for c in s { if c == " " { t.space(now: .distantPast) } else if c == "<" { t.delete() } else { t.type(String(c)) } } }

    var (t, p) = fresh()
    keys(t, "i dont know teh time. "); check("a sentence", p.before, "I don't know the time. ")
    (t, p) = fresh(); keys(t, "ana msh 3aref haro7 emta ya basha "); check("Franko", p.before, "Ana msh 3aref haro7 emta ya basha ")
    (t, p) = fresh(); keys(t, "you teh "); check("corrected", p.before, "You the ")
    check("the way back is offered", t.choices.first.map { "\($0.kind) \($0.text)" } ?? "", "back teh")
    keys(t, "<"); check("delete brings the word back", p.before, "You teh")
    keys(t, " "); check("and it stays", p.before, "You teh "); keys(t, "teh "); check("the next time too", p.before, "You teh teh ")
    (t, p) = fresh(); keys(t, "you teh "); t.choose(t.choices[0]); check("the way back in the bar", p.before, "You teh ")
    (t, p) = fresh(); keys(t, "see you tomorow"); check("the bar", t.choices.prefix(2).map { "\($0.kind) \($0.text)" }.joined(separator: ", "), "typed tomorow, fix tomorrow")
    t.choose(t.choices[0]); check("what was typed can be chosen", p.before, "See you tomorow ")
    (t, p) = fresh(); keys(t, "see you tomorow"); t.choose(t.choices[1]); keys(t, "."); check("a full stop after a chosen word", p.before, "See you tomorrow.")
    (t, p) = fresh(); keys(t, "ok"); t.space(now: Date(timeIntervalSince1970: 100)); t.space(now: Date(timeIntervalSince1970: 100.3)); check("two spaces", p.before, "Ok. ")
    check("a capital after it", "\(t.shift)", "on")
    (t, p) = fresh(Field(corrects: true, capitals: .none, exact: true)); keys(t, "teh@adn.com "); check("an address", p.before, "teh@adn.com ")
    (t, p) = fresh(); keys(t, "mail me at teh@adn.con "); check("an address in a message", p.before, "Mail me at teh@adn.con ")
    (t, p) = fresh(); keys(t, "see www.teh.adn "); check("a site", p.before, "See www.teh.adn ")
    (t, p) = fresh(); keys(t, "teh"); p.after = "me"; keys(t, " "); check("in the middle of a word", p.before, "Teh ")
    (t, p) = fresh(); keys(t, "one two"); t.deleteWord(); check("a whole word deleted", p.before, "One ")
    (t, p) = fresh(); t.pressShift(now: Date(timeIntervalSince1970: 1)); t.pressShift(now: Date(timeIntervalSince1970: 1.2)); keys(t, "nato"); check("capitals locked", p.before, "NATO")
    (t, p) = fresh(); t.options.correct = false; keys(t, "teh "); check("autocorrect turned off", p.before, "Teh ")
    (t, p) = fresh(); t.paste("hello teh"); check("pasted as it is", p.before, "hello teh")
    (t, p) = fresh(); for _ in 0..<4 { keys(t, "zorblax ") }; keys(t, "zorb"); check("a learned word is offered", t.choices.contains { $0.text.lowercased() == "zorblax" } ? "yes" : "no", "yes")
    (t, p) = fresh(); keys(t, "teh \u{2019}"); check("nothing breaks at a lone apostrophe", String(p.before.prefix(3)), "The")

    // what was learned survives, and what was copied too
    let dir = FileManager.default.temporaryDirectory.appendingPathComponent("keyboard-\(getpid())"); try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: dir) }
    let o = Owner(url: dir.appendingPathComponent("words.json")); Brain(file: file, owner: o).undone("Teh"); o.save()
    check("learned words are saved", "\(Brain(file: file, owner: Owner(url: dir.appendingPathComponent("words.json"))).look("teh", before: ["you"], fresh: false).fix ?? "stays")", "stays")
    let at = Date(), c = Clips(url: dir.appendingPathComponent("clips.json"))
    c.add("one", now: at); c.add("two", now: at); c.add("one", now: at); c.pin("two"); c.add("  \n", now: at)
    check("copied twice is there once", c.all.map(\.text).joined(separator: ","), "one,two"); check("pinned comes first", c.listed[0].text, "two")
    check("copies are saved", Clips(url: dir.appendingPathComponent("clips.json")).listed.map(\.text).joined(separator: ","), "two,one")
    c.add("482913", now: at); c.tidy(now: at + 700); check("a code goes after ten minutes", c.listed.map(\.text).joined(separator: ","), "two,one")
    for i in 0..<80 { c.add("n\(i)", now: at) }; check("fifty at most, and the pinned", "\(c.all.count)", "51")
    c.tidy(now: at + 8 * 86400); check("after a week only the pinned", c.listed.map(\.text).joined(separator: ","), "two")

    // the keys: every one can be hit in its middle, and nothing reaches over the edge
    for symbols in [false, true] { for globe in [false, true] {
        let k = Keys(symbols: symbols, width: 390, height: 240, globe: globe)
        check("each key is hit in its middle", "\(k.cells.indices.filter { k.at(k.cells[$0].midX, k.cells[$0].midY) != $0 }.count)", "0")
        check("keys stay inside", "\(k.cells.filter { $0.x < 0 || $0.x + $0.w > 390.01 || $0.y + $0.h > 240.01 }.count)", "0")
    } }
    let k = Keys(symbols: false, width: 390, height: 240, globe: false)
    let off = k.cells.filter { if case .text(let s) = $0.key, let p = Brain.place[s.utf8.first!], $0.row < 4 { let u = k.touch($0.midX, $0.midY); return abs(u.x - p.x) > 0.02 || abs(u.y - p.y) > 0.02 }; return false }
    check("touches are counted as the autocorrect counts", "\(off.count)", "0")

    if !wrong.isEmpty { failed = true; say("  wrong: " + wrong.joined(separator: "; ")) }
    say("Typing checks: \(right) of \(right + wrong.count) right -- \(wrong.isEmpty ? "PASS" : "FAIL")")
}
