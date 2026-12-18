#!/bin/bash
# Builds Talker for the iOS Simulator, shows the invented demo data and photographs each screen, then asks the
# stand-in API (tests/mock_api.py) for lines through the app's real request path. Meant for the build machine.
# Results: build-sim/shots/*.png, build-sim/tk-diag.log, build-sim/crashes/.
set -uo pipefail
cd "$(dirname "$0")/.."

BID=com.cobradarsh.talker
OUT=build-sim
APP="$OUT/Talker.app"
SHOTS="$OUT/shots"
rm -rf "$OUT"
mkdir -p "$APP" "$SHOTS" "$OUT/crashes"

echo "== build for the simulator"
set -e
ARCH="$(uname -m)"
SDK="$(xcrun --sdk iphonesimulator --show-sdk-path)"
# shellcheck disable=SC2046
xcrun --sdk iphonesimulator swiftc -target "$ARCH-apple-ios16.0-simulator" -sdk "$SDK" \
    -swift-version 5 -Onone -parse-as-library -module-name Talker \
    $(find App -name '*.swift' | sort) -o "$APP/Talker"
xcrun actool App/Assets.xcassets --compile "$APP" --platform iphonesimulator \
    --minimum-deployment-target 16.0 --target-device iphone \
    --app-icon AppIcon --output-partial-info-plist "$OUT/assets-info.plist" \
    --errors --warnings --output-format human-readable-text
cp App/Info.plist "$APP/Info.plist"
/usr/libexec/PlistBuddy -c "Merge $OUT/assets-info.plist" "$APP/Info.plist"
/usr/libexec/PlistBuddy -c "Delete :UIRequiredDeviceCapabilities" "$APP/Info.plist"
/usr/libexec/PlistBuddy -c "Set :CFBundleSupportedPlatforms:0 iPhoneSimulator" "$APP/Info.plist"
cp App/Resources/*.json "$APP/"
codesign --force --sign - --timestamp=none "$APP"

echo "== simulator device"
if [ "${TALKER_SIM:-}" = newest ]; then
    # The newest iOS on this machine that has a Pro Max (a runtime holding only a folding iPhone is not taken:
    # its two screens need a display number for every picture).
    DEV=$(xcrun simctl list devices available -j | python3 -c '
import json, re, sys
d = json.load(sys.stdin)["devices"]
def version(runtime):
    return tuple(int(n) for n in re.findall(r"[0-9]+", runtime.rsplit(".", 1)[-1]))
phones = [(version(rt), dev) for rt in d if "iOS" in rt for dev in d[rt] if dev["name"].startswith("iPhone")]
phones.sort(key=lambda p: p[0], reverse=True)
best = None
for ok in (lambda n: "Pro Max" in n, lambda n: "Duo" not in n and "Fold" not in n, lambda n: True):
    for _, dev in phones:
        if ok(dev["name"]):
            best = dev["udid"]
            break
    if best:
        break
print(best or "")')
    [ -n "$DEV" ] || { echo "no iPhone simulator on this machine"; xcrun simctl list devices available; exit 1; }
    xcrun simctl list devices available | grep -B60 "$DEV" | grep "^-- " | tail -1 | tee "$OUT/ios.txt" || true
    xcrun simctl list devices available | grep "$DEV" | tee "$OUT/device.txt" || true
else
xcrun simctl list runtimes
# The oldest iOS runtime from 16 up: the closest to the phone this is for (iOS 16.5).
RUNTIME="$(xcrun simctl list runtimes -j | python3 -c '
import json, sys
found = []
for runtime in json.load(sys.stdin)["runtimes"]:
    if runtime.get("isAvailable") and runtime["identifier"].startswith("com.apple.CoreSimulator.SimRuntime.iOS-"):
        version = [int(part) for part in runtime["version"].split(".")]
        if version >= [16, 0]:
            found.append((version, runtime["identifier"]))
found.sort()
print(found[0][1] if found else "")
')"
[ -n "$RUNTIME" ] || { echo "no iOS simulator runtime on this machine"; exit 1; }
echo "runtime: $RUNTIME"
DEV=""
for TYPE in "iPhone 14 Pro Max" "iPhone 15 Pro Max" "iPhone 16 Pro Max" "iPhone 16"; do
    if DEV="$(xcrun simctl create talker-check "$TYPE" "$RUNTIME" 2>/dev/null)"; then
        echo "device: $TYPE  $DEV"
        break
    fi
    DEV=""
done
[ -n "$DEV" ] || { echo "could not create a simulator device"; exit 1; }
fi
xcrun simctl bootstatus "$DEV" -b
xcrun simctl ui "$DEV" appearance dark
xcrun simctl install "$DEV" "$APP"
xcrun simctl launch "$DEV" "$BID"
set +e
sleep 10

DATA="$(xcrun simctl get_app_container "$DEV" "$BID" data)"
[ -d "$DATA" ] || { echo "the app has no data container"; exit 1; }
mkdir -p "$DATA/Library/Caches"
touch "$DATA/Library/Caches/tk-diag"       # turns the test hooks on; the app looks for it when it starts
LOG="$DATA/Library/Caches/tk-diag.log"
CMD="$DATA/Library/Caches/tk-diag-cmd"
shot() { sleep "${2:-1.5}"; xcrun simctl io "$DEV" screenshot "$SHOTS/$1.png" >/dev/null 2>&1 || echo "screenshot $1 failed"; }
xcrun simctl terminate "$DEV" "$BID"
sleep 2
shot 00-first-launch 0
xcrun simctl launch "$DEV" "$BID" -AppleLocale en_IN -AppleLanguages "(en-IN)"
sleep 8

enc() { python3 -c 'import sys, urllib.parse; print(urllib.parse.quote(sys.argv[1], safe=""))' "$1"; }
# `simctl openurl` makes the simulator ask "Open in Talker?", so hooks go in through the command file. The app
# takes the file when it reads it, and every hook writes a line to the log when it is done.
loglines() { if [ -f "$LOG" ]; then wc -l < "$LOG" | tr -d ' '; else echo 0; fi; }
diag() {
    local before i
    before="$(loglines)"
    printf '%s\n' "$1" > "$CMD.new"
    mv "$CMD.new" "$CMD"
    for i in $(seq 1 150); do [ -e "$CMD" ] || break; sleep 0.2; done
    for i in $(seq 1 150); do [ "$(loglines)" -gt "$before" ] && break; sleep 0.2; done
    sleep "${2:-0.8}"
}
waitlog() { local i; for i in $(seq 1 "${2:-120}"); do grep -q "$1" "$LOG" 2>/dev/null && return 0; sleep 0.5; done; echo "never logged: $1"; return 1; }

echo "== empty app"
diag state
shot 01-chats-empty
diag "tab?name=topics"; shot 02-topics
diag "scroll?to=games"; shot 03-topics-games
diag "scroll?to=rescues"; shot 04-topics-rescues
diag "scroll?to=tips"; shot 05-topics-tips
diag "topic?key=deck:food"; shot 06-deck-food
diag "expand?on=1"; shot 07-deck-food-open
diag "expand?on=0"
diag "topic?key=game:game-two-truths"; shot 08-game
diag "topic?key=rescue:rescue-one-word"; shot 09-rescue
diag "topic?key=plan:plan-coffee"; shot 10-plan
diag "topic?key=restart:restart-she-went-quiet"; shot 10b-restart-topic
diag "scroll?to=bottom"
diag back
diag "scroll?to=restarts"; shot 10c-topics-restarts
diag "tab?name=me"; shot 11-me
diag "scroll?to=claude"; shot 12-me-claude
diag "scroll?to=privacy"; shot 13-me-privacy
diag secretcheck
diag "tab?name=chats"
diag "new?show=1"; shot 14-new-match
diag dismiss

echo "== demo data (built-in library, no key)"
diag "demo"; shot 20-chats-demo
diag "open?index=0"; shot 21-match-top
diag "scroll?to=chat"; shot 22-match-chat
diag "scroll?to=replies"; shot 23-match-replies
diag "scroll?to=screenplay"; shot 24-match-screenplay
diag "expand?on=1"; shot 25-match-screenplay-open
diag "expand?on=0"
diag "scroll?to=bottom"; shot 26-match-bottom
diag "toast?text=Copied&app=Hinge"; shot 27-toast 0.6
diag "scroll?to=chat"
diag "thinking?on=1"; shot 28-thinking 2.5
diag "thinking?on=0"
diag "offline?task=reply"; diag "scroll?to=replies"; shot 29-offline-reply
diag "offline?task=screenplay"; diag "scroll?to=screenplay"; shot 30-offline-screenplay
diag "offline?task=more"; diag "scroll?to=bottom"; shot 31-offline-more
diag back
diag "open?index=1"; shot 32-match-opener
diag back
diag "open?index=2"; shot 33-match-short-reply
diag "offline?task=reply"; diag "scroll?to=replies"; shot 34-match-short-reply-offline
diag back

echo "== restart a chat"
diag "situations"; shot 35-restart-empty
diag "showsituation?index=1"; diag "scroll?to=result"; shot 36-restart-result
diag "expand?on=1"; diag "scroll?to=earlier"; shot 37-restart-result-end
diag "expand?on=0"
diag "situation?text=$(enc "She cancelled our coffee plan at the last minute and said something came up")"
diag "scroll?to=result"; shot 38-restart-library
diag "scroll?to=earlier"; shot 38b-restart-earlier
diag "situations?match=0"; shot 39-restart-for-match
diag back

echo "== plan a call or date"
diag "situations?mode=flow"; shot 50-flow-empty
diag "showsituation?index=1"; diag "scroll?to=result"; shot 51-flow-result
diag "cue?index=1&page=0"; shot 52-cue-first 2
diag "cue?index=1&page=4"; shot 53-cue-fifth 2
diag "cue?on=0"
diag "scroll?to=earlier"; shot 54-flow-earlier
diag "situation?kind=flow&minutes=45&text=$(enc "We are meeting for the first time on Sunday, a first date for coffee")"
diag "scroll?to=result"; shot 55-flow-date
diag back

echo "== the request path, against the stand-in API"
PORT=18766
python3 tests/mock_api.py "$PORT" > "$OUT/mock.log" 2>&1 &
MOCK=$!
for _ in $(seq 1 50); do curl -s -o /dev/null "http://127.0.0.1:$PORT/health" && break; sleep 0.1; done
KEYCHAIN_NOTE="the simulator has no saved key, so the app would use the library; the coach hook needs one"
echo "$KEYCHAIN_NOTE"
diag "base?url=$(enc "http://127.0.0.1:$PORT")"
diag "setkey?value=sk-ant-test-0000-slow"
diag keystate
diag "open?index=0"
diag "coach?task=reply"
shot 40-waiting 1.5
waitlog "coach reply ok" 60
diag "scroll?to=replies"; shot 41-answer-from-api
diag "scroll?to=chat"; shot 42-chat-after-answer
diag back
diag "situations?match=0"
diag "situation?text=$(enc "I got busy and did not reply to her for ten days")&match=0"
shot 44-restart-waiting 1.5
waitlog "situation ok" 60
diag "scroll?to=result"; shot 45-restart-from-api
diag "situation?kind=flow&minutes=30&text=$(enc "She gave me her number and asked if we could talk today")&match=0"
waitlog "flow ok" 60
diag "scroll?to=result"; shot 46-flow-from-api
diag back
diag "open?index=0"
diag "setkey?value=sk-ant-test-0000-bad"
diag "coach?task=screenplay"
waitlog "coach screenplay failed" 60
diag "scroll?to=chat"; shot 43-error
diag "setkey?value="
diag keystate
diag state
kill $MOCK 2>/dev/null

cp "$LOG" "$OUT/tk-diag.log" 2>/dev/null
cp "$HOME"/Library/Logs/DiagnosticReports/Talker* "$OUT/crashes/" 2>/dev/null
xcrun simctl shutdown "$DEV"
ls -la "$SHOTS" "$OUT/crashes"

echo "== results"
cat "$OUT/tk-diag.log"
FAIL=0
grep -q "library decks=16" "$OUT/tk-diag.log" || { echo "FAIL: the library did not load"; FAIL=1; }
grep -q "problems=0" "$OUT/tk-diag.log" || { echo "FAIL: library problems"; FAIL=1; }
grep -q "coach reply ok replies=3 beats=1 transcript=2" "$OUT/tk-diag.log" || { echo "FAIL: no answer through the request path"; FAIL=1; }
grep -q "situation asked id=true offline=true replies=3 beats=2 acts=1 read=Closest match: she cancelled or postponed the plan." "$OUT/tk-diag.log" || { echo "FAIL: the built-in restart playbook was not used"; FAIL=1; }
grep -q -E "flow asked id=true offline=true replies=3 beats=1[0-9] acts=8 read=She agreed to meet" "$OUT/tk-diag.log" || { echo "FAIL: the built-in date flow was not used"; FAIL=1; }
grep -q "flow ok replies=3 beats=1 avoid=true" "$OUT/tk-diag.log" || { echo "FAIL: no flow through the request path"; FAIL=1; }
grep -q "cue true beats=1[0-9]" "$OUT/tk-diag.log" || { echo "FAIL: the cue cards did not open"; FAIL=1; }
grep -q "library decks=16 .* flows=2" "$OUT/tk-diag.log" || { echo "FAIL: the flows did not load"; FAIL=1; }
grep -q "situation ok replies=3 beats=1 avoid=true" "$OUT/tk-diag.log" || { echo "FAIL: no restart answer through the request path"; FAIL=1; }
grep -q "library decks=16 .* restarts=13" "$OUT/tk-diag.log" || { echo "FAIL: the restart playbooks did not load"; FAIL=1; }
grep -q "secretcheck .*stored=true readback=true .*cleared=true key=none" "$OUT/tk-diag.log" || { echo "FAIL: a key could not be stored and read back"; FAIL=1; }
grep -q "coach screenplay failed: Anthropic did not accept the key" "$OUT/tk-diag.log" || { echo "FAIL: a refused key was not reported"; FAIL=1; }
[ -z "$(ls "$OUT/crashes" 2>/dev/null)" ] || { echo "FAIL: crash reports"; FAIL=1; }
exit $FAIL
