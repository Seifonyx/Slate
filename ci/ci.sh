#!/bin/bash
# Everything the build Mac does: the autocorrect's tests, the keyboard for the iPhone, and its tests on a simulator.
# Every check ends in a line "... checks: X of Y right -- PASS" or FAIL; summary.txt collects them.
set -u
cd "$(dirname "$0")/.." || exit 1
XCODEGEN_VERSION=2.49.0
RES=build/results; rm -rf "$RES"; mkdir -p "$RES" build
NAME=$(cat ci/name.txt); BUILD=$(git rev-list --count HEAD 2>/dev/null || echo 1)
say() { echo "$@" | tee -a "$RES/summary.txt"; }
limit() { perl -e 'alarm shift; exec @ARGV or exit 127' "$@"; }

(limit 900 bash Engine/test.sh > "$RES/engine.txt" 2>&1; echo $? > "$RES/engine.exit") &
ENGINE=$!

XG=$HOME/.cache/xcodegen-$XCODEGEN_VERSION/xcodegen/bin/xcodegen
if [ ! -x "$XG" ]; then
    mkdir -p "$HOME/.cache/xcodegen-$XCODEGEN_VERSION"
    curl -fsSL -o /tmp/xcodegen.zip "https://github.com/yonaskolb/XcodeGen/releases/download/$XCODEGEN_VERSION/xcodegen.zip" && unzip -qo /tmp/xcodegen.zip -d "$HOME/.cache/xcodegen-$XCODEGEN_VERSION"
fi
"$XG" generate --quiet || { say "project checks: XcodeGen failed -- FAIL"; exit 1; }
SET="KEYBOARD_NAME=$NAME CURRENT_PROJECT_VERSION=$BUILD CODE_SIGNING_ALLOWED=NO"
errors() { grep -E "error:|BUILD FAILED|ARCHIVE FAILED" "$1" | sort -u | head -30; }

SIM=$(xcrun simctl list -j devices available | python3 -c '
import json, re, sys
best = []
for r, ds in json.load(sys.stdin)["devices"].items():
    m = re.search(r"iOS-(\d+)-(\d+)", r)
    if m: best += [((d["name"] == "iPhone 17", int(m[1]), int(m[2])), d["udid"], d["name"], r) for d in ds if d["name"].startswith("iPhone")]
best.sort(); print(best[-1][1]); print(best[-1][2:], file=sys.stderr)')
(limit 60 xcrun simctl boot "$SIM"; limit 400 xcrun simctl bootstatus "$SIM" -b) > "$RES/simulator.txt" 2>&1 &
BOOT=$!
if limit 900 xcodebuild build-for-testing -project Keyboard.xcodeproj -scheme Host -sdk iphonesimulator -destination 'generic/platform=iOS Simulator' \
    ARCHS=arm64 -derivedDataPath build/sim $SET > "$RES/sim-build.txt" 2>&1 < /dev/null; then SIMBUILD=yes; else SIMBUILD=no
    say "simulator build checks: 0 of 1 right -- FAIL"; errors "$RES/sim-build.txt" | tee -a "$RES/summary.txt"; fi

if [ $SIMBUILD = yes ]; then
    if limit 900 xcodebuild build -project Keyboard.xcodeproj -target KeyboardExtension -configuration Release -sdk iphoneos -arch arm64 \
        SYMROOT="$PWD/build/device" OBJROOT="$PWD/build/device-obj" $SET > "$RES/device-build.txt" 2>&1 < /dev/null; then
        X=build/device/Release-iphoneos/Keyboard.appex
        # inside Tandem it is Tandem's
        /usr/libexec/PlistBuddy -c "Set :CFBundleIdentifier com.kdt.livecontainer.Keyboard" "$X/Info.plist"
        codesign --force --sign - "$X"
        python3 ci/check.py "$X" "$NAME" | tee -a "$RES/summary.txt"
        (cd build/device/Release-iphoneos && zip -qry "$OLDPWD/$RES/Keyboard.appex.zip" Keyboard.appex)
    else say "iPhone build checks: 0 of 1 right -- FAIL"; errors "$RES/device-build.txt" | tee -a "$RES/summary.txt"; fi
    wait $BOOT; tail -1 "$RES/simulator.txt"
    APP=build/sim/Build/Products/Debug-iphonesimulator/Host.app
    limit 90 xcrun simctl install "$SIM" "$APP"
    limit 60 xcrun simctl spawn "$SIM" defaults write com.apple.keyboard.preferences DidShowContinuousPathIntroduction -bool true
    limit 1500 xcodebuild test-without-building -xctestrun "$(ls build/sim/Build/Products/*.xctestrun | head -1)" -destination "id=$SIM" \
        -resultBundlePath "$RES/tests.xcresult" > "$RES/tests.txt" 2>&1 < /dev/null
    grep -E "checks: |WRONG|switches until|no keyboard at all|Settings: |MB in use|iOS asked|the line became|keyboard begins|error: -\[|Fatal|crash" "$RES/tests.txt" | sort -u | cut -c1-400 | tee -a "$RES/summary.txt"
    for t in "Typing on the screen" "Holding keys" "Clipboard" "Installed keyboard" "Swiping" "Emoji" "Your words and phrases" "Name" "Coming back"; do grep -q "^$t checks" "$RES/tests.txt" || say "$t checks: no result -- FAIL"; done
    # numbers only (Board.note): how much memory it takes, and how often iOS started it
    limit 60 xcrun simctl spawn "$SIM" log show --last 40m --style compact --predicate 'subsystem == "io.github.seifonyx.keyboard"' > "$RES/keyboard-log.txt" 2>&1
    # what iOS itself says about starting and showing it, for the day it doesn't come up (only the simulator's own test texts)
    limit 90 xcrun simctl spawn "$SIM" log show --last 25m --style compact --predicate 'process == "Keyboard" OR (process == "Host" AND (category CONTAINS[c] "keyboard" OR category CONTAINS[c] "input" OR category CONTAINS[c] "extension" OR eventMessage CONTAINS[c] "keyboard")) OR (process == "runningboardd" AND eventMessage CONTAINS[c] "seifonyx")' 2>&1 | gzip > "$RES/ios-log.txt.gz"
    # nothing of the ones before may stay: iOS ends a keyboard that grows with every switch
    python3 - "$RES/keyboard-log.txt" <<'PY' | tee -a "$RES/summary.txt"
import re, sys
t = [l for l in open(sys.argv[1]) if " Keyboard[" in l]
n = [int(x) for l in t for x in re.findall(r"(\d+) at once", l)]
mb = [int(x) for l in t for x in re.findall(r"opened.*: (\d+) MB", l)]
# testReturning closes the page 15 times with the keyboard up, and iOS doesn't tell the keyboard: six may stay (makeRoom)
ok = [len(n) > 50, max(n, default=99) <= 7, len(mb) > 9 and max(mb[-5:]) <= max(mb[2:5]) + 12]
print(f"  opened {len(n)} times, {max(n, default=0)} at once at most, {mb[2:5]} MB at first and {mb[-5:]} at the end")
print(f"Memory checks: {sum(ok)} of 3 right -- {'PASS' if all(ok) else 'FAIL'}")
PY
    limit 90 xcrun xcresulttool export attachments --path "$RES/tests.xcresult" --output-path "$RES/pictures" > /dev/null 2>&1
    cp "$HOME/Library/Logs/DiagnosticReports/"{Host,Keyboard}*.ips "$RES/" 2>/dev/null && say "crash checks: a crash report was written -- FAIL"
fi
wait $ENGINE; grep -E "checks|wrong|error|changed" "$RES/engine.txt" | tee -a "$RES/summary.txt"
rm -rf "$RES/tests.xcresult"
echo; echo "===== summary"; cat "$RES/summary.txt"
! grep -q -- "-- FAIL" "$RES/summary.txt"
