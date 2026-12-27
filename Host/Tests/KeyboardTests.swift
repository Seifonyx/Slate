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
    private func any(_ id: String) -> XCUIElement { app.descendants(matching: .any).matching(identifier: id).firstMatch }
    /// All keys from one look at the screen: asking for each takes a second.
    private func learnPlaces() throws {
        places = [:]
        func walk(_ s: XCUIElementSnapshot) { if s.identifier.hasPrefix("key-") { places[s.identifier] = CGPoint(x: s.frame.midX, y: s.frame.midY) }; s.children.forEach(walk) }
        walk(try app.snapshot())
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
        check("all keys are there", places.count == 41, "\(places.count)")
        check("the numbers are above the letters", (places["key-1"]?.y ?? 0) < (places["key-q"]?.y ?? 0) - 20)
        press("ana msh 3aref ")
        check("Franko stays", text == "Ana msh 3aref ", text)
        press("tomorow")
        check("the bar offers the right word", any("bar-1").label == "tomorrow", any("bar-1").label)
        picture("1-typing")
        press(" "); check("an English typo is fixed", text == "Ana msh 3aref tomorrow ", text)
        press("<"); check("delete puts it back", text == "Ana msh 3aref tomorow", text)
        press("  "); check("two spaces make a full stop", text == "Ana msh 3aref tomorow. ", text)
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

    func testClipboard() throws {
        open("-copy", "See you at the cafe at 7")
        XCTAssertTrue(any("bar-clipboard").waitForExistence(timeout: 10))
        let ask = XCUIApplication(bundleIdentifier: "com.apple.springboard").buttons["Allow Paste"]
        if ask.waitForExistence(timeout: 2) { ask.tap() }
        check("a new copy is offered at once", any("bar-0").waitForExistence(timeout: 4) && any("bar-0").label.hasPrefix("Paste"), any("bar-0").label)
        any("bar-clipboard").tap()
        check("the copy is in the list", app.staticTexts["See you at the cafe at 7"].waitForExistence(timeout: 4)); picture("4-clipboard")
        any("panel-settings").tap(); check("settings", any("set-correct").waitForExistence(timeout: 3)); picture("5-settings"); any("panel-back").tap()
        app.staticTexts["See you at the cafe at 7"].tap()
        check("a tap pastes it", text == "See you at the cafe at 7", text)
        check("and the keys are back", any("key-q").waitForExistence(timeout: 3))
        end("Clipboard")
    }

    /// The extension itself, as iOS starts it. ci.sh has put it on the simulator's list of keyboards.
    func testInstalled() throws {
        open("-real", "YES")
        app.textViews["paper"].tap()
        for _ in 0..<4 where !any("key-q").waitForExistence(timeout: 5) {
            let next = app.buttons["Next keyboard"]
            if next.exists { next.tap() }
        }
        picture("6-installed")
        check("iOS shows the keyboard", any("key-q").exists)
        if any("key-q").exists {
            try learnPlaces(); press("ezayak teh ")
            check("it types into another app", text.hasPrefix("Ezayak "), text); picture("7-installed-typed")
        }
        end("Installed keyboard")
    }
}
