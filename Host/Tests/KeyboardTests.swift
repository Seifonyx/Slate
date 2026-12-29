import XCTest

/// The keyboard under real fingers. Each test ends with one line for ci/ci.sh.
final class KeyboardTests: XCTestCase {
    private var app: XCUIApplication!, right = 0, wrong = [String]()
    private var places = [String: CGPoint]()

    override func setUp() { continueAfterFailure = true; right = 0; wrong = []; places = [:] }

    private func open(_ arguments: String...) {
        app = XCUIApplication(); app.launchArguments = arguments; app.launch()
        XCTAssertTrue(app.textViews["paper"].waitForExistence(timeout: 20))
    }
    private func check(_ what: String, _ ok: Bool, _ got: String = "") {
        if ok { right += 1 } else { wrong.append(what + (got.isEmpty ? "" : " (\(got))")) }
        print("  \(ok ? "right" : "WRONG"): \(what)\(ok || got.isEmpty ? "" : " -- got \(got)")")
    }
    private func end(_ name: String) {
        print("\(name) checks: \(right) of \(right + wrong.count) right -- \(wrong.isEmpty && right > 0 ? "PASS" : "FAIL")")
        XCTAssertTrue(wrong.isEmpty, wrong.joined(separator: "; "))
    }
    private var text: String { app.textViews["paper"].value as? String ?? "" }
    /// An installed keyboard writes from another process: the page has it a moment later.
    private func reads(_ want: String) -> Bool {
        for _ in 0..<20 { if text == want { return true }; usleep(150_000) }
        return false
    }
    private func any(_ id: String) -> XCUIElement { app.descendants(matching: .any).matching(identifier: id).firstMatch }
    private func tab(_ name: String) { any("panel-tabs").buttons[name].tap(); usleep(400_000) }
    /// Scrolls the panel until this can be tapped.
    private func reach(_ e: XCUIElement) -> Bool {
        let box = any("panel").frame
        // down to the end, then up again: where iOS says something is that isn't on the screen can't be relied on
        for i in 0..<18 {
            if e.exists, e.frame.height > 0, e.frame.minY > box.minY + 50, e.frame.maxY < box.maxY - 4 { return true }
            let up = i > 8
            point(CGPoint(x: 90, y: up ? box.maxY - 90 : box.maxY - 30))
                // held at the end, so that the list doesn't glide on past it
                .press(forDuration: 0.05, thenDragTo: point(CGPoint(x: 90, y: up ? box.maxY - 30 : box.maxY - 130)), withVelocity: .slow, thenHoldForDuration: 0.3)
            usleep(500_000)
        }
        return false
    }
    /// All keys from one look at the screen: asking for each takes a second.
    private func learnPlaces() throws {
        places = [:]
        func walk(_ s: XCUIElementSnapshot) { if s.identifier.hasPrefix("key-") { places[s.identifier] = CGPoint(x: s.frame.midX, y: s.frame.midY) }; s.children.forEach(walk) }
        walk(try app.snapshot())
        // an installed keyboard counts from its own top: iOS's globe is right below it, 7 points into its strip
        if let q = places["key-q"], q.y < 300 {
            let down = app.buttons["Next keyboard"].frame.minY - 7 - 292
            for k in places.keys { places[k]!.y += down }
            print("  the keyboard begins at \(down)")
        }
    }
    private func point(_ p: CGPoint) -> XCUICoordinate { app.coordinate(withNormalizedOffset: .zero).withOffset(CGVector(dx: p.x, dy: p.y)) }
    private func press(_ s: String) {
        for c in s {
            let id = c == " " ? "key-space" : c == "<" ? "key-delete" : "key-\(c)"
            guard let p = places[id] else { wrong.append("no key \(id)"); return }
            point(p).tap()
        }
    }
    private func picture(_ name: String) {
        let a = XCTAttachment(screenshot: XCUIScreen.main.screenshot()); a.name = name; a.lifetime = .keepAlways; add(a)
    }

    func testTyping() throws {
        open()
        XCTAssertTrue(any("key-q").waitForExistence(timeout: 10)); try learnPlaces()
        check("all keys are there", places.count == 44, "\(places.count)")
        check("the numbers are above the letters", (places["key-1"]?.y ?? 0) < (places["key-q"]?.y ?? 0) - 20)
        press("ana msh 3aref ")
        check("Franko stays", text == "Ana msh 3aref ", text)
        press("tomorow")
        check("the bar offers the right word", any("bar-1").label == "tomorrow", any("bar-1").label)
        picture("1-typing")
        press(" "); check("an English typo is fixed", text == "Ana msh 3aref tomorrow ", text)
        press("<"); check("delete puts it back", text == "Ana msh 3aref tomorow", text)
        point(places["key-space"]!).doubleTap(); check("two spaces make a full stop", text == "Ana msh 3aref tomorow. ", text)
        end("Typing on the screen")
    }

    func testHolding() throws {
        open("-light", "YES")
        XCTAssertTrue(any("key-q").waitForExistence(timeout: 10)); try learnPlaces()
        press("ok")
        let one = places["key-1"]!
        point(one).press(forDuration: 0.9); check("a held number gives its sign", text == "Ok!", text)
        point(places["key-delete"]!).press(forDuration: 1.2); check("delete held empties it", text == "", text)
        press("abc"); point(places["key-space"]!).press(forDuration: 0.6, thenDragTo: point(CGPoint(x: places["key-space"]!.x - 60, y: places["key-space"]!.y)))
        press("z"); check("space held moves the cursor", text.count == 4 && !text.lowercased().hasSuffix("z"), text)
        picture("2-daylight")
        any("key-symbols").tap(); try learnPlaces(); check("signs", places["key-@"] != nil); picture("3-signs")
        end("Holding keys")
    }

    /// A line through the middle of the keys, at the pace of a finger.
    private func draw(_ word: String) {
        let p = word.compactMap { places["key-\($0)"] }
        // XCTest draws straight lines only: one with two ends
        point(p[0]).press(forDuration: 0.02, thenDragTo: point(p[p.count - 1]), withVelocity: XCUIGestureVelocity(rawValue: 500), thenHoldForDuration: 0)
    }

    func testSwiping() throws {
        open()
        XCTAssertTrue(any("key-q").waitForExistence(timeout: 10)); try learnPlaces(); sleep(1)
        press("so "); draw("or")
        check("a line becomes a word", ["So or", "So our", "So it", "So poor"].contains(text) || text.count > 4 && !text.hasSuffix(" "), text)
        let swiped = text
        press("<"); check("delete takes it back whole", text == "So ", text)
        press("one two three")
        let d = places["key-delete"]!, unit = (places["key-w"]!.x - places["key-q"]!.x)
        point(d).press(forDuration: 0.05, thenDragTo: point(CGPoint(x: d.x - unit * 1.9, y: d.y)), withVelocity: XCUIGestureVelocity(rawValue: 250), thenHoldForDuration: 0.1)
        check("sliding on delete takes words", text == "So one ", text); picture("8-words-gone")
        check("they are offered back", any("bar-0").label.hasPrefix("Put back"), any("bar-0").label)
        any("bar-0").tap(); check("and come back", text == "So one two three", text)
        print("  the line became: \(swiped)")
        end("Swiping")
    }

    func testEmoji() throws {
        open()
        XCTAssertTrue(any("key-q").waitForExistence(timeout: 10)); try learnPlaces()
        press("ba7bk"); check("an emoji for a Franko word", (0..<3).contains { let b = any("bar-\($0)"); return b.exists && b.label == "\u{2764}\u{FE0F}" })
        picture("9-emoji-offered"); press(" ")
        any("key-emoji").tap(); check("the list opens", any("emoji-0-0").waitForExistence(timeout: 4)); picture("10-emoji")
        any("emoji-0-0").tap(); check("a tap writes one", text.count == 7, text)
        any("emoji-search").tap(); press("pizza"); check("search finds it", any("found-0").waitForExistence(timeout: 3)); picture("11-emoji-search")
        any("found-0").tap(); check("and writes it", text.hasSuffix("\u{1F355}"), text)
        press("ok"); check("the keys type again", text.hasSuffix("ok"), text)
        end("Emoji")
    }

    func testClipboard() throws {
        open("-copy", "See you at the cafe at 7")
        XCTAssertTrue(any("bar-clipboard").waitForExistence(timeout: 10)); try learnPlaces()
        let ask = XCUIApplication(bundleIdentifier: "com.apple.springboard").buttons["Allow Paste"]
        if ask.waitForExistence(timeout: 2) { ask.tap() }
        check("a new copy is offered at once", any("bar-0").waitForExistence(timeout: 4) && any("bar-0").label.hasPrefix("Paste"), any("bar-0").label)
        any("bar-clipboard").tap()
        check("the copy is in the list", app.staticTexts["See you at the cafe at 7"].waitForExistence(timeout: 4)); picture("4-clipboard")
        tab("Settings"); check("settings are one tap away", any("set-correct").waitForExistence(timeout: 3)); picture("5-settings"); tab("Copied")
        check("one search button, not two over each other", app.buttons.matching(identifier: "panel-more").count == 1)
        any("panel-more").tap(); press("zzz"); check("a search for what isn't there", !any("found-0").exists)
        press("<<<cafe"); check("copies are searched", any("found-0").waitForExistence(timeout: 3) && any("found-0").label.contains("cafe")); picture("12-clipboard-search")
        any("find-end").tap(); check("and back to the list", any("clip-0").waitForExistence(timeout: 3))
        app.staticTexts["See you at the cafe at 7"].tap()
        check("a tap pastes it", text == "See you at the cafe at 7", text)
        check("and the keys are back", any("key-q").waitForExistence(timeout: 3))
        end("Clipboard")
    }

    func testOwnWords() throws {
        open()
        XCTAssertTrue(any("key-q").waitForExistence(timeout: 10)); try learnPlaces()
        any("bar-clipboard").tap(); tab("Phrases"); picture("13-no-phrases")
        any("panel-first").tap(); press("adr"); point(places["key-enter"]!).tap()
        press("12 nile street"); picture("14-new-phrase"); any("find-save").tap()
        check("the phrase is in its list", any("phrase-0").waitForExistence(timeout: 3)); picture("15-phrases")
        tab("Words"); any("panel-first").tap()
        point(places["key-shift"]!).tap(); press("zamalek"); any("find-save").tap()
        check("the word is in its list", any("word-0").waitForExistence(timeout: 3)); picture("16-words")
        check("under what was added by hand", app.staticTexts["Added by you"].exists)
        tab("Settings"); check("settings", any("set-correct").waitForExistence(timeout: 3))
        picture("17-settings")
        // that it changes the keyboard is in testInstalled: only iOS makes room for a higher one
        check("the height can be chosen", reach(any("set-height"))); picture("18-settings-more")
        check("vibration has its strength", reach(any("set-strength"))); any("set-tap").tap(); usleep(500_000)
        check("and without it there is none", !any("set-strength").exists); picture("19-settings-sound")
        any("panel-back").tap(); sleep(1); try learnPlaces()
        press("adr "); check("the phrase is written out", text == "12 nile street ", text)
        press("zama"); check("the word is offered", (0..<3).contains { any("bar-\($0)").label == "Zamalek" })
        press("<<<<25"); any("key-symbols").tap(); try learnPlaces(); press("*4"); picture("20-sum")
        check("the sum is offered", any("bar-0").label == "100", any("bar-0").label); any("bar-0").tap(); check("and written", text == "12 nile street 100", text)
        end("Your words and phrases")
    }

    /// The first thing on the screen whose name begins with one of these, scrolling down to it.
    private func row(_ a: XCUIApplication, _ names: String..., scroll: Int = 5) -> XCUIElement? {
        let p = NSCompoundPredicate(orPredicateWithSubpredicates: names.map { NSPredicate(format: "label BEGINSWITH %@", $0) })
        for i in 0...scroll {
            for kind in [XCUIElement.ElementType.cell, .button, .staticText, .switch] {
                let e = a.descendants(matching: kind).matching(p).firstMatch
                if e.waitForExistence(timeout: i == 0 && kind == .cell ? 4 : 0.5), e.isHittable { return e }
            }
            if i < scroll { a.swipeUp(velocity: .slow) }
        }
        return nil
    }

    /// Turns the keyboard on in Settings, the way it is done on the phone.
    private func turnOn(_ s: XCUIApplication) -> Bool {
        s.launch()
        for (n, names) in [["General"], ["Keyboard"], ["Keyboards"], ["Add New Keyboard"], ["Slate", "Keyboard test"]].enumerated() {
            guard let r = names.count == 1 ? row(s, names[0]) : row(s, names[0], names[1]) else {
                print("  no \(names[0]) in Settings"); picture("20-settings-lost"); print(s.debugDescription.prefix(9000)); return false
            }
            if n > 2 { picture("2\(n)-settings") }
            print("  Settings: \(r.label)"); r.tap(); sleep(1)
        }
        picture("25-settings-added")
        return true
    }

    /// The extension itself, as iOS starts it.
    func testInstalled() throws {
        let settings = XCUIApplication(bundleIdentifier: "com.apple.Preferences")
        check("Settings has it on its list", turnOn(settings))
        // Allow Full Access
        if let r = row(settings, "Slate", "Keyboard test", scroll: 0) {
            r.tap(); sleep(1)
            let full = settings.switches.firstMatch
            if full.waitForExistence(timeout: 3) {
                full.coordinate(withNormalizedOffset: CGVector(dx: 0.9, dy: 0.5)).tap()
                for a in [settings, XCUIApplication(bundleIdentifier: "com.apple.springboard")] { let b = a.buttons["Allow"]; if b.waitForExistence(timeout: 2) { b.tap(); break } }
                sleep(1); picture("26-full-access"); check("full access can be turned on", full.value as? String == "1", "\(full.value ?? "")")
            }
        }
        open("-real", "YES", "-copy", "See you at 7")
        app.textViews["paper"].tap()
        for _ in 0..<4 where !any("key-q").waitForExistence(timeout: 5) {
            let next = app.buttons["Next keyboard"]
            if next.exists { next.tap() } else { print("  no keyboard at all, tapped again"); app.textViews["paper"].tap() }
        }
        picture("6-installed")
        check("iOS shows the keyboard", any("key-q").exists)
        if any("key-q").exists {
            let ask = XCUIApplication(bundleIdentifier: "com.apple.springboard").buttons["Allow Paste"]
            let asked = ask.waitForExistence(timeout: 3); if asked { picture("27-asked"); ask.tap() }
            print("  iOS asked before the clipboard was read: \(asked)")
            check("the copy is offered", any("bar-0").waitForExistence(timeout: 4) && any("bar-0").label.hasPrefix("Paste"))
            try learnPlaces(); press("ezayak tomorow ")
            check("it types into another app", reads("Ezayak tomorrow "), text)
            press("<"); check("and takes a correction back", reads("Ezayak tomorow"), text)
            let t = places["key-t"]!, g = places["key-g"]!, n = text.count
            point(CGPoint(x: t.x + 1, y: (t.y + g.y) / 2)).tap(); usleep(700_000); check("the gaps between the keys work", text.count == n + 1, text); press("<")
            press(" so "); draw("or"); sleep(1); check("a line becomes a word", text.count > 19, text); picture("7-installed-typed")
            any("key-emoji").tap(); check("the emoji open", any("emoji-0-0").waitForExistence(timeout: 4)); picture("29-installed-emoji"); any("emoji-back").tap(); sleep(1)
            any("bar-clipboard").tap(); tab("Settings")
            let high = any("set-height").buttons["High"], low = any("panel").frame.height, there = reach(high)
            check("the height is in the settings", there)
            if there { high.tap(); sleep(1); picture("32-installed-high") }
            check("the keys can be made higher", any("panel").frame.height > low + 20, "\(low) \(any("panel").frame.height)")
            any("set-height").buttons["Normal"].tap(); sleep(1); check("and normal again", abs(any("panel").frame.height - low) < 1)
            let facts = app.staticTexts.matching(NSPredicate(format: "label CONTAINS 'MB in use'")).firstMatch
            _ = reach(facts); print("  \(facts.exists ? facts.label : "no facts")"); picture("28-facts")
        }
        end("Installed keyboard")
    }

    /// Switched away and back again and again, and out of the app and in: it has to be there each time. XCTest goes by the
    /// alphabet, and testInstalled, which adds the keyboard, has to come first.
    func testReturning() throws {
        open("-real", "YES"); app.textViews["paper"].tap()
        /// Apple's keyboard sometimes has one of its own above the one at the bottom.
        func globe() -> XCUIElement { let all = app.buttons.matching(identifier: "Next keyboard"); return all.element(boundBy: max(0, all.count - 1)) }
        func arrives(_ most: Int) -> Int? {
            for n in 0...most {
                if any("key-q").waitForExistence(timeout: n == 0 ? 0.3 : 1.6) { return n }
                let next = globe()
                if n < most, next.waitForExistence(timeout: 2) { next.tap() }
            }
            return nil
        }
        guard arrives(6) != nil else { check("iOS shows the keyboard", false); end("Coming back"); return }
        var rounds = [Int](), lost = 0
        for i in 0..<64 {
            // the page is closed with the keyboard up, as happens all day, and the next one has to get it too
            if i > 0, i % 4 == 0 { app.terminate(); app.launch(); app.textViews["paper"].tap(); if arrives(6) == nil { lost += 1 }; print("  round \(i): a new page") }
            globe().tap(); usleep(i % 3 == 0 ? 100_000 : 700_000)
            if let n = arrives(6) { rounds.append(n) } else { lost += 1; picture("30-lost-\(i)"); app.textViews["paper"].tap() }
        }
        let usual = Dictionary(grouping: rounds) { $0 }.max { $0.value.count < $1.value.count }?.key ?? 0
        print("  switches until it was back: \(rounds), lost \(lost)")
        check("it comes back with the same number of switches", lost == 0 && rounds.allSatisfy { $0 <= usual }, "\(rounds)")
        var gone = 0
        for i in 0..<8 {
            XCUIDevice.shared.press(.home); usleep(600_000); app.activate(); app.textViews["paper"].tap()
            if !any("key-q").waitForExistence(timeout: 4) { gone += 1; picture("31-gone-\(i)"); _ = arrives(6) }
        }
        check("it is there after leaving the app", gone == 0, "\(gone) of 8 times not")
        end("Coming back")
    }

    /// What iOS calls it.
    func testName() throws {
        let s = XCUIApplication(bundleIdentifier: "com.apple.Preferences"); s.launch()
        for n in ["General", "Keyboard", "Keyboards"] { row(s, n)?.tap(); sleep(1) }
        let names = s.cells.allElementsBoundByIndex.map(\.label)
        check("iOS lists it", names.contains { $0.hasPrefix("Slate") })
        // the app's name comes after the line break, where nobody sees it
        check("by its own name only", !names.contains { $0.hasPrefix("Slate \u{2014}") }, "\(names)")
        for c in s.cells.allElementsBoundByIndex { print("  a name: \(c.label.debugDescription) / \(c.staticTexts.allElementsBoundByIndex.map(\.label))") }
        picture("40-name-settings")
        open("-real", "YES"); app.textViews["paper"].tap()
        let g = app.buttons["Next keyboard"]
        if g.waitForExistence(timeout: 5) { g.press(forDuration: 1.2); sleep(1); picture("41-name-list") }
        end("Name")
    }
}
