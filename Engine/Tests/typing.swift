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

    // swiping
    var rng = SystemRandomNumberGenerator2(seed: 3)
    func swipe(_ t: Typist, _ w: String) { t.swipe(drawn(w, &rng, care: 0.4)) }
    (t, p) = fresh(); swipe(t, "good"); swipe(t, "morning"); check("two swipes, with a space", p.before, "Good morning")
    keys(t, "x"); check("a letter after a swipe starts a word", p.before, "Good morning x")
    (t, p) = fresh(); swipe(t, "morning"); keys(t, "."); swipe(t, "thanks"); check("a full stop between", p.before, "Morning. Thanks")
    (t, p) = fresh(); keys(t, "hello "); swipe(t, "there"); keys(t, "<"); check("delete takes a swipe back whole", p.before, "Hello ")
    (t, p) = fresh(); swipe(t, "hello"); let other = t.choices.first { $0.kind == .swap }
    if let other { t.choose(other); check("another word for the swipe", p.before, other.text); keys(t, " "); check("and it stays", p.before, other.text + " ") } else { check("others are offered", "none", "some") }
    (t, p) = fresh(); keys(t, "ana msh "); swipe(t, "3ayez"); check("Franko is swiped, numbers too", p.before, "Ana msh 3ayez")
    (t, p) = fresh(Field(corrects: true, capitals: .none, exact: true)); swipe(t, "hello"); check("no swiping in an address", p.before, "")

    // deleting by sliding
    (t, p) = fresh(); keys(t, "one two three"); t.deleteWord(); t.deleteWord(); check("two words gone", p.before, "One ")
    check("they can come back", t.choices.first.map { "\($0.kind) \($0.text)" } ?? "", "restore two three")
    t.bringBack(); check("the first of them", p.before, "One two "); t.bringBack(); check("and the second", p.before, "One two three")
    t.bringBack(); check("and then there is nothing left", p.before, "One two three")
    t.deleteWord(); t.deleteWord(); t.choose(t.choices[0]); check("all at once from the bar", p.before, "One two three")
    t.deleteWord(); keys(t, "x"); t.bringBack(); check("typing on forgets them", p.before, "One two x")

    (t, p) = fresh(); keys(t, "one two three"); t.deleteWord(); p.before = "Somewhere else "; t.arrived()
    check("nothing is offered back elsewhere", t.choices.contains { $0.kind == .restore } ? "offered" : "", "")
    (t, p) = fresh(); keys(t, "secret words"); t.deleteWord(); t.deleteWord(); t.opened()
    check("nor when the keyboard opens again", t.choices.contains { $0.kind == .restore } ? "offered" : "", "")
    t.bringBack(); check("and sliding brings nothing back there", p.before, "")

    // a correction that was deleted isn't made again
    (t, p) = fresh(); keys(t, "you teh <"); check("deleting a correction is enough", t.brain.owner.refuses("teh") ? "learned" : "", "learned")
    for _ in 0..<3 { keys(t, "<") }; keys(t, "teh "); check("typed anew it stays", p.before, "You teh ")
    (t, p) = fresh(); keys(t, "you teh "); t.deleteWord(); keys(t, "teh teh "); check("deleted as a word and typed again", p.before, "You teh teh ")
    (t, p) = fresh(); keys(t, "you teh end"); for _ in 0..<7 { keys(t, "<") }; check("letter by letter too", p.before, "You "); keys(t, "teh "); check("and it stays", p.before, "You teh ")
    (t, p) = fresh(); keys(t, "you teh "); t.deleteWord(); keys(t, "ok "); check("only deleting it teaches nothing for good", t.brain.owner.mine.contains { $0.word == "teh" } ? "learned" : "", "")
    (t, p) = fresh(); keys(t, "you teh "); t.deleteWord(); t.bringBack(); keys(t, "and teh "); check("nor when it came back", p.before, "You the and the ")
    (t, p) = fresh(); keys(t, "you teh <"); t.brain.owner.forget("teh"); t.opened(); keys(t, " teh "); check("forgotten, it is corrected again", p.before, "You the the ")

    // the person's own words and phrases
    (t, p) = fresh(); t.brain.owner.add("Zamalek"); keys(t, "in zama"); check("an added word is offered as it was written", t.choices.contains { $0.text == "Zamalek" } ? "yes" : "\(t.choices.map(\.text))", "yes")
    (t, p) = fresh(); t.brain.owner.setPhrase("Adr", "12 Nile Street, Cairo"); keys(t, "adr"); check("a phrase is offered", t.choices.contains { $0.kind == .fix && $0.text.hasPrefix("12 Nile") } ? "yes" : "", "yes")
    keys(t, " "); check("and written out", p.before, "12 Nile Street, Cairo "); keys(t, "<"); check("delete takes it back", p.before, "Adr"); keys(t, " adr "); check("and it goes on working", p.before, "Adr 12 Nile Street, Cairo ")
    (t, p) = fresh(); t.options.correct = false; t.brain.owner.setPhrase("adr", "Home"); keys(t, "teh adr "); check("without autocorrect too", p.before, "Teh Home ")
    check("a phrase needs one word", t.brain.owner.setPhrase("a b", "x") ? "taken" : "refused", "refused")
    t.brain.owner.forgetEverything(); check("forgetting keeps the phrases", "\(t.brain.owner.phrases.count)", "1")

    // typos in an added word, and the groups of the list
    (t, p) = fresh(); t.brain.owner.add("Zamalek"); keys(t, "we live in zamlek "); check("a slip in an added word", p.before, "We live in Zamalek ")
    keys(t, "ana f zamalk "); t.brain.owner.refuse("wnat"); check("the groups of words", t.brain.owner.mine.map { "\($0.word) \($0.kind)" }.joined(separator: ","), "Zamalek added,wnat leftAlone")
    (t, p) = fresh(); t.brain.owner.add("Seif"); keys(t, "ana sayef enta shayef "); check("Franko near an added word stays", p.before, "Ana sayef enta shayef ")

    // the word before, once it is known what follows
    var backs = [String]()
    for (a, b) in [("i went tp the shop ", "I went to the shop "), ("one og the best ", "One of the best "), ("i want ti go ", "I want to go "), ("it is oj the table ", "It is on the table "), ("this is mt house ", "This is my house ")] {
        (t, p) = fresh(); keys(t, a); if p.before != b { backs.append(p.before) }
    }
    check("small words are put right by what follows", backs.joined(separator: ", "), "")
    (t, p) = fresh(); keys(t, "ana msh aref te elly da "); check("not in Franko", p.before, "Ana msh aref te elly da ")

    // fingers
    (t, p) = fresh(); let all = Keys(symbols: false, width: 390, height: 240, globe: false)
    for _ in 0..<40 { for c in "the " { if c == " " { t.space(now: .distantPast) } else { let m = Brain.place[c.asciiValue!]!; t.type(String(c), touch: Touch(x: m.x + 0.2, y: m.y + 0.1)) } } }
    let leans = t.brain.owner.lean[UInt8(ascii: "t")]; check("it learns where a finger lands", leans.map { $0.x > 0.12 && $0.x < 0.22 && $0.y > 0.05 ? "yes" : "\($0)" } ?? "none", "yes")
    check("and for the other keys a little", t.brain.owner.lean[UInt8(ascii: "p")].map { $0.x > 0.05 ? "yes" : "\($0)" } ?? "none", "yes")
    var strayed = 0
    for before in ["", "t", "th", "3a", "msh", "q", "zx"] { for (i, c) in all.cells.enumerated() { for (dx, dy) in [(0.0, 0.0), (0.27, 0.2), (-0.27, -0.2), (0.27, -0.27)] {
        if all.at(c.midX + dx * all.unit, c.midY + dy * c.h, leaning: t.brain.owner.lean, odds: t.brain.odds(after: before, before: ["i", "am"])) != i { strayed += 1 }
    } } }
    check("near its middle a key is always that key", "\(strayed)", "0")
    let t1 = all.cells.first { $0.key == .text("t") }!, edge = t1.x + 0.03 * all.unit
    check("between two keys the likelier one", "\(all.cells[all.at(edge, t1.midY, leaning: [:], odds: t.brain.odds(after: "ba", before: ["i", "am"]))].key == .text("r") || all.cells[all.at(edge, t1.midY)].key == .text("t"))", "true")
    check("in a number only the place counts", t.brain.odds(after: "25", before: []) == nil ? "yes" : "", "yes")
    (t, p) = fresh(Field(corrects: true, capitals: .none, exact: true)); check("in a password too", t.odds == nil ? "yes" : "", "yes")

    // what comes next in Franko
    (t, p) = fresh(); keys(t, "ana msh 3aref "); check("Franko has guesses from the start", t.choices.contains { $0.kind == .next && ["enta", "law", "ezay"].contains($0.text) } ? "yes" : "\(t.choices.map(\.text))", "yes")
    t.options.franko = false; t.arrived(); check("the switch turns them off", t.choices.filter { ["enta", "law", "ezay"].contains($0.text) }.map(\.text).joined(), "")
    keys(t, "mawgo"); check("and the words too", t.choices.contains { $0.text.hasPrefix("mawgo") && $0.kind == .other } ? "offered" : "", ""); keys(t, " "); check("Franko stays all the same", p.before, "Ana msh 3aref mawgo ")
    (t, p) = fresh(); for _ in 0..<2 { keys(t, "ana 3ayez koshary. ") }; keys(t, "ana 3ayz "); check("learned, however it is spelled", t.choices.first?.text ?? "", "koshary")
    (t, p) = fresh(); for _ in 0..<3 { keys(t, "ana rayeh elgam3a. ") }; for _ in 0..<2 { keys(t, "enta rayeh elshoghl. ") }; keys(t, "enta rayeh "); check("two words decide before one", t.choices.first?.text ?? "", "elshoghl")

    // sums
    for (a, b) in [("25*4", "100"), ("i owe 12.5+7.5", "20"), ("(3+4)*2=", "14"), ("25x4", "100"), ("1,000 / 8", "125"), ("200+10%", "220"), ("200*15%", "30"), ("10/3=", "3.333333"), ("2-5=", "-3"), ("call 5 25*4", "100"),
                   ("29/12/2026", ""), ("24/7", ""), ("010-123-456", ""), ("7-8", ""), ("ana3*4", ""), ("5/0=", ""), ("max 3", ""), ("25*", ""), ("3.5", ""), ("2026", "")] { check("the sum \(a)", Sum.last(in: a)?.result ?? "", b) }
    (t, p) = fresh(); keys(t, "so 25*4"); check("a sum is offered", t.choices.first.map { "\($0.kind) \($0.text)" } ?? "", "sum 100"); t.choose(t.choices[0]); check("and takes its place", p.before, "So 100")
    keys(t, "<"); check("delete brings it back", p.before, "So 25*4"); keys(t, "="); t.choose(t.choices[0]); check("after = it is added", p.before, "So 25*4=100")

    // emoji
    let book = Emoji(path: here + "/Resources/emoji.txt")
    check("all emoji are there", book.groups.reduce(0) { $0 + $1.items.count } > 800 ? "yes" : "\(book.groups.reduce(0) { $0 + $1.items.count })", "yes")
    check("each is one sign", book.groups.flatMap(\.items).filter { $0.text.count != 1 }.map(\.text).joined(), "")
    check("found by a word", book.find("pizza").first ?? "", "\u{1F355}"); check("found in Franko", book.find("mabrook").first ?? "", "\u{1F389}"); check("found by a beginning", book.find("egy").first ?? "", "\u{1F1EA}\u{1F1EC}")
    (t, p) = fresh(); t.emoji = book; keys(t, "ba7bk"); check("offered while typing", t.choices.last.map { "\($0.kind)" } ?? "", "emoji")
    if let e = t.choices.last { t.choose(e) }; check("it goes after the word", p.before, "Ba7bk \u{2764}\u{FE0F}")
    keys(t, " tomorow "); check("and typing goes on", p.before, "Ba7bk \u{2764}\u{FE0F} tomorrow ")
    (t, p) = fresh(); t.emoji = book; keys(t, "happy "); check("offered after the word too", t.choices.last.map { "\($0.kind)" } ?? "", "emoji")
    check("old settings get the new switches", (try? JSONDecoder().decode(Options.self, from: Data("{\"correct\":false}".utf8))).map { "\($0.correct) \($0.swipe) \($0.emoji) \($0.franko) \($0.height)" } ?? "", "false true true true 1")

    // what was learned survives, and what was copied too
    let dir = FileManager.default.temporaryDirectory.appendingPathComponent("keyboard-\(getpid())"); try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: dir) }
    let o = Owner(url: dir.appendingPathComponent("words.json")); Brain(file: file, owner: o).undone("Teh"); o.save()
    check("an old count of words is still read", (try? JSONDecoder().decode(Typist.Tally.self, from: Data("{\"words\":7,\"fixed\":2,\"takenBack\":1}".utf8))).map { "\($0.words) \($0.aimed)" } ?? "", "7 0")
    check("learned words are saved", "\(Brain(file: file, owner: Owner(url: dir.appendingPathComponent("words.json"))).look("teh", before: ["you"], fresh: false).fix ?? "stays")", "stays")
    try? Data("{\"words\":{\"zorblax\":{\"n\":5,\"day\":1,\"keep\":true}},\"pairs\":{},\"franko\":0.5}".utf8).write(to: dir.appendingPathComponent("old.json"))
    check("what an older version learned is still there", Owner(url: dir.appendingPathComponent("old.json")).mine.map(\.word).joined(), "zorblax")
    for (a, b) in [("https://a.b/c", "link"), ("see www.x.com now", "link"), ("miruro.tv", "link"), ("482913", "code"), ("Your code is 482913.", "code"), ("a@b.com", "mail"), ("+20 100 123 4567", "phone"), ("see you at 7", "text"), ("in 2026 we go", "text")] { check("a copy: \(a)", "\(Clips.kind(a))", b) }
    check("the code in a message", Clips.code(in: "Your code is 482913. Don't share it") ?? "", "482913")
    let at = Date(), c = Clips(url: dir.appendingPathComponent("clips.json"))
    c.add("one", now: at); c.add("two", now: at); c.add("one", now: at); c.pin("two"); c.add("  \n", now: at)
    check("copied twice is there once", c.all.map(\.text).joined(separator: ","), "one,two"); check("pinned comes first", c.listed[0].text, "two")
    check("copies are saved", Clips(url: dir.appendingPathComponent("clips.json")).listed.map(\.text).joined(separator: ","), "two,one")
    check("copies are searched", c.find("tw").map(\.text).joined(separator: ","), "two")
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
