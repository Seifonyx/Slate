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
    limit 900 xcodebuild test-without-building -xctestrun "$(ls build/sim/Build/Products/*.xctestrun | head -1)" -destination "id=$SIM" \
        -resultBundlePath "$RES/tests.xcresult" > "$RES/tests.txt" 2>&1 < /dev/null
    grep -E "checks: |WRONG|Settings: |MB in use|iOS asked|the line became|keyboard begins|error: -\[|Fatal|crash" "$RES/tests.txt" | sort -u | cut -c1-400 | tee -a "$RES/summary.txt"
    for t in "Typing on the screen" "Holding keys" "Clipboard" "Installed keyboard" "Swiping" "Emoji" "Coming back"; do grep -q "^$t checks" "$RES/tests.txt" || say "$t checks: no result -- FAIL"; done
    # numbers only (Board.note): how much memory it takes, and how often iOS started it
    limit 60 xcrun simctl spawn "$SIM" log show --last 30m --style compact --predicate 'subsystem == "io.github.seifonyx.keyboard"' > "$RES/keyboard-log.txt" 2>&1
    limit 90 xcrun xcresulttool export attachments --path "$RES/tests.xcresult" --output-path "$RES/pictures" > /dev/null 2>&1
    # which name shows as Slate alone
    n=0
    while IFS= read -r v; do
        n=$((n + 1)); X=$APP/PlugIns/Keyboard.appex/Info.plist
        python3 - "$X" "$APP/Info.plist" "$v" <<'PY'
import plistlib, sys
x, a, v = sys.argv[1:]
p = plistlib.load(open(x, "rb")); h = plistlib.load(open(a, "rb"))
h["CFBundleDisplayName"] = "Tandem"; h["CFBundleName"] = "Host"
p["CFBundleDisplayName"] = "Slate"
if v == "newline": p["CFBundleDisplayName"] = "Slate\n"
elif v == "separator": p["CFBundleDisplayName"] = "Slate\u2028"
elif v == "wide": p["CFBundleDisplayName"] = "Slate" + "\u2003" * 40
elif v == "bundlename": h["CFBundleName"] = "Slate"
elif v == "same": h["CFBundleDisplayName"] = "Slate"
plistlib.dump(p, open(x, "wb")); plistlib.dump(h, open(a, "wb"))
PY
        limit 90 xcrun simctl install "$SIM" "$APP"
        limit 240 xcodebuild test-without-building -xctestrun "$(ls build/sim/Build/Products/*.xctestrun | head -1)" -destination "id=$SIM" -only-testing:HostTests/KeyboardTests/testName \
            -resultBundlePath "$RES/name-$n.xcresult" > "$RES/name-$v.txt" 2>&1 < /dev/null
        limit 60 xcrun xcresulttool export attachments --path "$RES/name-$n.xcresult" --output-path "$RES/name-$v" > /dev/null 2>&1; rm -rf "$RES/name-$n.xcresult"
        say "name $v: $(grep -E '^  a name' "$RES/name-$v.txt" | grep -i slate | head -2 | tr '\n' ' ')"
    done <<'V'
plain
newline
separator
wide
bundlename
same
V
    cp "$HOME/Library/Logs/DiagnosticReports/"{Host,Keyboard}*.ips "$RES/" 2>/dev/null && say "crash checks: a crash report was written -- FAIL"
fi
wait $ENGINE; grep -E "checks|wrong|error|changed" "$RES/engine.txt" | tee -a "$RES/summary.txt"
rm -rf "$RES/tests.xcresult"
echo; echo "===== summary"; cat "$RES/summary.txt"
! grep -q -- "-- FAIL" "$RES/summary.txt"
