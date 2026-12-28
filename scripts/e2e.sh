#!/bin/sh
# End to end checks. They run a throwaway copy of Unpill under its own identifier, with a test app
# that uses no microphone, camera or screen. An installed Unpill and its apps are not touched.
# The copy runs without a window. Takes about three minutes.
#   ./scripts/e2e.sh
set -u
cd "$(dirname "$0")/.."

UNPILL_ID=com.firas.unpill.e2e
PROBE_ID=com.firas.unpill.e2e.probe
JOB="gui/$(id -u)/$UNPILL_ID.app.$PROBE_ID"
SUPPORT="$HOME/Library/Application Support/$UNPILL_ID"
PREFS="$HOME/Library/Preferences/$UNPILL_ID.plist"
failures=0

[ -d build/Unpill.app ] || ./build.sh >/dev/null || exit 1
work=$(mktemp -d "${TMPDIR:-/tmp}/unpill-e2e.XXXXXX") || exit 1
work=$(cd "$work" && pwd -P)    # the real path, as process listings show it
mkdir -p "$work/A/UnpillProbe.app/Contents/MacOS" "$work/B"
unpill="$work/Unpill.app"

pass() { echo "PASS  $1"; }
fail() { echo "FAIL  $1"; failures=$((failures + 1)); }
# Match the probe's own PID records even when the process name has no directory.
probes() {
    for candidate in $(pgrep -x UnpillProbe); do
        if grep -qs "^$candidate " "$work/A/probe.log" "$work/B/probe.log"; then echo "$candidate"; fi
    done
}
# True when one of the three processes above this one is Unpill's screen session.
# (sh has no local variables: `up` must not be a name a caller loops with.)
hidden() {
    up=$1
    for _ in 1 2 3; do
        up=$(ps -o ppid= -p "$up" 2>/dev/null | tr -d ' ')
        [ -n "$up" ] && [ "$up" -gt 1 ] || return 1
        ps -o command= -p "$up" 2>/dev/null | grep -q -- "-S unpill.$PROBE_ID " && return 0
    done
    return 1
}
hidden_probe() { for p in $(probes); do hidden "$p" && { echo "$p"; return 0; }; done; return 1; }
usual_probe() { for p in $(probes); do hidden "$p" || { echo "$p"; return 0; }; done; return 1; }
# wait_for <seconds> <command...>: true as soon as the command succeeds.
wait_for() {
    n=$(($1 * 5)); shift
    while [ "$n" -gt 0 ]; do "$@" >/dev/null 2>&1 && return 0; sleep 0.2; n=$((n - 1)); done
    return 1
}
no_probes() { [ -z "$(probes)" ]; }
quit_probes() { for p in $(probes); do kill "$p" 2>/dev/null; done; wait_for 10 no_probes; }
starts() { grep -c " $1 " "$2/probe.log" 2>/dev/null || true; }

JOBFILE="$SUPPORT/Jobs/$UNPILL_ID.app.$PROBE_ID.plist"
unpill_runs() { pgrep -f "$unpill/Contents/MacOS/Unpill"; }
unpill_gone() { ! unpill_runs >/dev/null; }
stop_unpill() { pkill -f "$unpill/Contents/MacOS/Unpill" 2>/dev/null; wait_for 10 unpill_gone; }
# set_list <entry>...: what the copy finds on its list when it next starts. A list that is already
# there also makes the copy skip its first run, so it never registers a login item.
set_list() { defaults write "$UNPILL_ID" apps -array "$@"; }
entry() { echo "{ bundleID = \"$PROBE_ID\"; path = \"$1\"; enabled = $2; }"; }
# -startHidden: the copy works without opening its window, so the checks never take the screen.
start_unpill() { open -g -n "$unpill" --args -startHidden YES; wait_for 10 unpill_runs || return 1; sleep 1; }
# Each check starts from a fresh copy, so one check's restarts don't count against the next.
fresh() { quit_probes; stop_unpill; set_list "$(entry "$1" 1)"; start_unpill; }
job_gone() { ! launchctl print "$JOB" >/dev/null 2>&1 && [ ! -e "$JOBFILE" ]; }

helper_running() {
    [ -f "$work/B/child.pid" ] || return 1
    helper=$(cat "$work/B/child.pid")
    [ "$(ps -p "$helper" -o command=)" = "/bin/sleep 41" ]
}

cleanup() {
    stop_unpill
    quit_probes
    if helper_running; then kill "$helper" 2>/dev/null; fi
    launchctl bootout "$JOB" 2>/dev/null
    sleep 3    # macOS writes the settings file once more after the app has gone
    defaults delete "$UNPILL_ID" >/dev/null 2>&1
    rm -f "$PREFS"
    rm -rf "$SUPPORT" "$HOME/Library/Saved Application State/$UNPILL_ID.savedState"
    case "$work" in */unpill-e2e.*) rm -rf "$work" ;; esac
}
trap cleanup EXIT

# The copy of Unpill, under its own identifier.
cp -R build/Unpill.app "$unpill"
/usr/libexec/PlistBuddy -c "Set :CFBundleIdentifier $UNPILL_ID" "$unpill/Contents/Info.plist"
codesign --force --sign - "$unpill" 2>/dev/null

# The test app.
probe="$work/A/UnpillProbe.app"
cat > "$probe/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
<key>CFBundleName</key><string>UnpillProbe</string>
<key>CFBundleIdentifier</key><string>$PROBE_ID</string>
<key>CFBundleExecutable</key><string>UnpillProbe</string>
<key>CFBundlePackageType</key><string>APPL</string>
<key>LSUIElement</key><true/>
</dict></plist>
PLIST
swiftc -O scripts/Probe.swift -o "$probe/Contents/MacOS/UnpillProbe" || exit 1
codesign --force --sign - "$probe" 2>/dev/null

start_unpill_first() { set_list "$(entry "$probe" 1)"; start_unpill; }
start_unpill_first || { fail "the copy of Unpill did not start"; exit 1; }

# 1. An app on the list that opens the usual way is restarted under Unpill.
open -g "$probe"
if wait_for 15 hidden_probe; then pass "opened the usual way: restarted with its pill hidden"
else fail "opened the usual way: not restarted under Unpill"; fi

# 2. A second copy opening must not cost the copy that is already hidden.
first=$(hidden_probe)
open -g -n "$probe"
sleep 5
if [ -n "$first" ] && kill -0 "$first" 2>/dev/null; then pass "second copy opened: the hidden copy kept running"
else fail "second copy opened: the hidden copy was quit"; fi

# An app that updates itself opens the new version a moment before the old one quits. Once the
# hidden copy has gone, the copy that has only just opened takes its place.
kill "$first" 2>/dev/null
only_hidden() { p=$(hidden_probe) && [ "$p" != "$first" ] && ! usual_probe >/dev/null; }
if wait_for 20 only_hidden; then pass "hidden copy quit beside a new one (an update): the new one was restarted hidden"
else fail "hidden copy quit beside a new one (an update): the new one kept its pill"; fi

# 3. An app that was moved still works: Unpill restarts the copy that was opened.
fresh "$probe"
mv "$probe" "$work/B/UnpillProbe.app"
probe="$work/B/UnpillProbe.app"
open -g "$probe"
if wait_for 15 hidden_probe && grep -q "^$(hidden_probe) hidden $work/B/" "$work/B/probe.log"; then
    pass "moved to another folder: restarted from where it is now"
else
    fail "moved to another folder: quit and not started again"
fi
sleep 1
if defaults read "$UNPILL_ID" apps | grep -q "$work/B/"; then pass "moved to another folder: the list follows it"
else fail "moved to another folder: the list still has the old place"; fi

# 4. A helper the app starts before it quits (an updater does this) outlives it.
fresh "$probe"
touch "$work/B/child.flag"
open -g "$probe"
wait_for 15 helper_running
sleep 3
if helper_running; then pass "helper started by a hidden app: outlived the app"
else fail "helper started by a hidden app: died with the app"; fi
if helper_running; then kill "$helper" 2>/dev/null; fi
rm -f "$work/B/child.flag"

# 5. An app that keeps coming back the usual way is given up on, and stays given up on.
fresh "$probe"
touch "$work/B/bounce.flag"
before=$(starts hidden "$work/B")
open -g "$probe"
sleep 14
tries=$(($(starts hidden "$work/B") - before))
if usual_probe >/dev/null && [ "$tries" -ge 1 ] && [ "$tries" -le 2 ]; then pass "keeps coming back the usual way: left alone after $tries tries"
else fail "keeps coming back the usual way: $tries tries, running the usual way: $(usual_probe >/dev/null && echo yes || echo no)"; fi
quit_probes
sleep 62    # past the two tries a minute
open -g "$probe"
sleep 8
if [ "$(($(starts hidden "$work/B") - before))" = "$tries" ]; then pass "given up on: not bounced again a minute later"
else fail "given up on: bounced again a minute later"; fi
rm -f "$work/B/bounce.flag"

# 6. Switched off, then taken off the list, while it runs hidden: the app is left running, and
#    its job and job file go once it has quit.
for change in "switched off" "taken off the list"; do
    fresh "$probe"
    open -g "$probe"
    wait_for 15 hidden_probe
    running=$(hidden_probe)
    stop_unpill
    if [ "$change" = "switched off" ]; then set_list "$(entry "$probe" 0)"; else set_list; fi
    start_unpill
    sleep 3
    if [ -n "$running" ] && kill -0 "$running" 2>/dev/null; then pass "$change while hidden: the app kept running"
    else fail "$change while hidden: the app was killed"; fi
    quit_probes
    if wait_for 10 job_gone; then pass "$change while hidden: job and file gone once it quit"
    else fail "$change while hidden: job or file left behind"; fi
done

# 7. A file or link opens the opted-in app normally. The same process must still have it
# after the launch observer has had time to request a restart.
stop_unpill
set_list "{ bundleID = \"$PROBE_ID\"; path = \"$probe\"; enabled = 1; manualRestartsOnly = 1; }"
start_unpill || { fail "manual restarts: Unpill did not start"; exit 1; }
document="$work/B/Notes + 100%.txt"
touch "$document"
for item in "$document" "unpill-test://example.invalid/open?q=two%20words#section"; do
    rm -f "$work/B/received"
    open -g -a "$probe" "$item"
    wait_for 10 test -f "$work/B/received"
    sleep 4
    pid=$(usual_probe)
    if [ -n "$pid" ] && [ "$(cat "$work/B/received")" = "$pid $item" ] && ! hidden_probe >/dev/null; then
        pass "manual restarts: original process kept ${item##*/}"
    else
        fail "manual restarts: original process or opening event lost for ${item##*/}"
    fi
    quit_probes
done

echo
[ "$failures" -eq 0 ] && echo "All checks passed." || echo "$failures check(s) failed."
exit "$failures"
