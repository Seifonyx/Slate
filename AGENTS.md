# Slate

A keyboard extension for one owner's iPhone (iOS 27), installed inside Tandem. Numbers above the letters, an autocorrect
that fixes English and leaves Franko alone, a clipboard. The name is in `ci/name.txt` only.

## Rules
- **Franko is never changed**, not even when it is spelled wrong, and nothing is ever turned into Arabic. A test holds this at 100%.
- **Never log, print or send what somebody types or copies.** Logs hold numbers only (`Board.note`). No network code: `ci/check.py` fails on it.
- Graphite and dark navy (`Look.swift`). Plain words in everything people read.
- Nothing counts as fixed until the owner has confirmed it on the phone.
- Everything is free. No keeper that holds a Mac between pushes here: GitHub disabled Actions for Tandem, and that may be why.
- Don't build Tandem in this repository. Only the finished keyboard goes into Tandem's .ipa (see Install).

## Map
- `Engine/Sources`: no UIKit, runs anywhere. `Brain` decides what was meant, `WordFile` reads words.bin, `Franko` is how words sound,
  `Swipe` reads a word from a line, `Emoji` finds emoji, `Owner` what it learned, `Typist` turns keys into text (undo, capitals, full stops), `Clips` the clipboard's list, `Keys` where keys are.
- `Keyboard/Sources`: `Board` is the whole keyboard, `KeysView` the touches, `BarView`. `Panel/` is what takes the place of the keys:
  four tabs (Copied, Phrases, Words, Settings), each a list of named groups. A new setting is one line in `PanelView.fill`.
  `FindView` is the line the keys write into for the keyboard itself: emoji and clipboard search, a new word, a new phrase (`Board.Ask`).
  `Kept` is read once and shared by every keyboard iOS makes in one process; `Diary` counts the times iOS ended it while it was open.
  `Keyboard/Extension` is what iOS starts. iOS keeps every controller it makes, one per switch, so each has a `Board` only while it is
  seen, and at most six have one (an app closed with the keyboard up never says so: iOS lets go of the controller and keeps its view, so the board goes in `deinit`). The Mac's "Memory checks" fail when more than seven are there at once, or when the memory grows with the switches.
- `Host`: an app for the tests only. `-real YES` uses the installed extension, otherwise the board is shown directly.
- `data/franko.txt`, `chat.txt`, `capitals.txt` and `tools/` make `Engine/Resources/words.bin`. The lists in `downloads/` aren't in git.

## How the autocorrect decides
- English and Franko compete for each word: how common the word is after the words before it, against how the letters look.
  `Brain.language` weighs the last six words. The word is changed only when English wins by `Weights.margin`.
- A slip costs by where the finger came down, not only by which key was hit.
- Deleting right after a correction brings the typed word back, and it is never corrected again (`Owner.refused`). A corrected word that
  was deleted some other way is only a doubt (`Owner.doubts`): typed again it stays, and that makes it lasting.
- What comes next is learned three ways: after the last two words, after the last one, and after one that sounds like it, so Franko
  spellings count together. `Starters` has common Franko pairs until enough is learned. The switch "Franko suggestions" only takes
  Franko out of the bar; Franko stays unchanged either way.
- `Sum` offers the result of a sum. Dates, telephone numbers and 24/7 aren't sums; its checks are in `Engine/Tests/typing.swift`.
- `Owner.Saved` reads what older versions wrote: a new field needs `decodeIfPresent`, or everything learned is lost.
- `Franko.skeleton` and `skeleton` in tools/build_lexicon.py have the same rules: change both.

- `Keys.at` with `Brain.odds`: a touch between two keys goes to the likelier letter (Franko's and English's letters, weighed by
  `language`). Within 0.3 of a key's middle it is always that key; in numbers and exact fields only the place counts. This is what
  helps Franko, which is never corrected. `Owner.lean` is where this person's fingers land, learned from words that are certain.
- `Brain.again`: with the next English word known, the word before is looked at once more. Delete takes both back.
- An English word is changed into another only when every wrong letter was hit near the right one (`Change.beside`).
- Words added by hand (`Owner.added`) are put right when they are typed wrong. Learned ones aren't: they may be another Franko spelling.

## When it doesn't come up
- If iOS has to start the process first and that takes too long, it stays with the keyboard it has, and the next switch works. So Slate has to stay
  small enough not to be ended. Settings, About tells how often it was started, the slowest start, and how often it was made but not shown.
- `ios-log.txt.gz` in the results has what iOS itself says about every start; `step` lines in keyboard-log.txt are Slate's own side.
- Once (run 52540088286) it happened with the process running, within 1.4 s. Cause not known. 64 of 64 came back in run 52565226071.

## Test
- `Engine/Tests/people.swift` types whole messages with sloppy fingers. `tools/tests/people.sh judge` (this PC, 20 s) gives the
  numbers to compare: 1.1.0 left 660 of 2662 English slips and 986 of 1051 Franko ones, 1.2.0 leaves 334 and 625, and spoils no right word.
  Tune with `tune.sh` on the `tune` half only. The fingers are made up, so the phone may differ.
- Engine, on this PC in 20 seconds: `wsl -d Ubuntu -- bash /mnt/d/Development/Projects/Keyboard/Engine/test.sh -v` (Git Bash:
  `MSYS_NO_PATHCONV=1`). It uses the Swift that is already in that Ubuntu. UIKit can't be checked here, only read:
  `swiftc -frontend -parse`.
- After changing `data/` or `tools/`: `python -X utf8 tools/build_lexicon.py`, and `tools/build_emoji.py` for the emoji.
- Everything else: push. `.github/workflows/build.yml` runs `ci/ci.sh` on a Mac; the artifact `results` has `summary.txt`, the tests'
  pictures and `Keyboard.appex.zip`.
- "Job was not acquired by Runner" means GitHub had no Mac for 15 minutes: `gh run rerun`. `testInstalled` turns the keyboard on in
  Settings. The keys' places there count from the keyboard's own top.
- A word that was changed wrongly on the phone: add the message to `Engine/Tests/franko-chats.txt` first, then fix it.

## Install
- iOS limits: 3 self-installed apps and 10 App IDs a week on a free account; the keyboard takes the 10th. That is why it lives in Tandem.
- `python tools/into_tandem.py <Tandem.ipa> <Keyboard.appex.zip> <out.ipa>` puts it in. Every later Tandem .ipa needs this too, or
  the update takes the keyboard away.
- The clipboard and the vibration need Allow Full Access, which iOS gives no other way.
- Under Add New Keyboard iOS lists it by the app's name (Tandem); after that it is "Slate" and " — Tandem". The line break at the end of
  its name (`project.yml`) puts the second part on a line iOS never shows (tried with five others, iOS 26.5, 29 December 2026).
- Installed, `Board.onTray` lets iOS's rounded tray show. The ground stays 2% opaque: touches fall through clear places.
