#!/bin/bash
# shellcheck disable=SC2034 # CASE is read by lib.sh's check
# debug_mover reads the log folder and the skip file list as age_mover does, and runs nothing a setting holds. zip is a
# stand-in that keeps what it was given in $T/zipped
. "$(dirname "$0")/lib.sh"
if ! awk '$5 ~ "^/(boot|mnt|tmp)(/|$)" || $5 ~ "^/usr/local(/emhttp(/plugins)?)?$" || $5 ~ "^/(var|(var/)?run(/mover\\..*)?)$" { exit 1 }' /proc/self/mountinfo; then
    echo "test_debug_mover.sh writes /boot, /mnt/user, /tmp, /var/run's mover files and Unraid's plugin folder, and one is a mount here: start it with tests/age_mover/run.sh" >&2
    exit 2
fi
cat >"$T/bin/zip" <<EOF
#!/bin/bash
rm -rf "$T/zipped" && cp -a . "$T/zipped"
EOF
chmod 755 "$T/bin/zip"
CFG=/boot/config/plugins/ca.mover.tuning/ca.mover.tuning.cfg

CASE='loggingFolder = "/mnt/user/logs" and filelistv = "/mnt/user/skip.txt"'
mkdir -p "${CFG%/*}" /mnt/user/logs/ca.mover.tuning
cp "$PLUGIN/default.cfg" "$CFG"
sed -i 's|^loggingFolder=.*|loggingFolder = "/mnt/user/logs"|; s|^filelistv=.*|filelistv = "/mnt/user/skip.txt"|' "$CFG"
# shellcheck disable=SC2016 # the line holds the command as written
printf '\nnote="$(touch %s/ran)"\n' "$T" >>"$CFG"
echo 'a log line' >/mnt/user/logs/ca.mover.tuning/Mover_tuning_2026-12-03.log
echo '/mnt/user/sh/keep.txt' >/mnt/user/skip.txt
timeout 120 "$PLUGIN/debug_mover" >"$T/debug.out" 2>&1
check "the log folder's log is in the package" "a log line" \
    "$(cat "$T/zipped/PLUGIN/Logs/Mover_tuning_2026-12-03.log.txt" 2>&1)"
check "the skip file list's one line is in the package" 1 "$(grep -vc '^# Warning' "$T/zipped/PLUGIN/mover_ignore.txt" 2>&1)"
CASE='a command saved in a setting'
check "it does not run" no "$([ -e "$T/ran" ] && echo yes || echo no)"

CASE="a move's log lines, rsync's /./ after the pool"
mkdir -p /boot/config/shares
touch /boot/config/shares/Backups.cfg "/boot/config/shares/TV Shows.cfg"
{
    echo '2026-12-03 01:00:00 Moving "/mnt/cache/./Backups/Photos/a b.jpg"  to  "/mnt/user0/"'
    echo '2026-12-03 01:00:01 Synchronizing  "/mnt/cache/./Private/x.txt"  to  "/mnt/user0/"'
    echo '2026-12-03 01:00:02 Moving "/mnt/cache/Private/./Backups/y"  to  "/mnt/user0/"'
    echo '2026-12-03 01:00:03 Moving "/mnt/cache/./TV Shows/S01/e 1.mkv"  to  "/mnt/user0/"'
} >/mnt/user/logs/ca.mover.tuning/Mover_tuning_2026-12-03.log
timeout 120 "$PLUGIN/debug_mover" >"$T/debug.out" 2>&1
check "a share right after /./ is kept, one with a space too; the names below it and a folder that is no share are dashed, before /./ too" "$(printf '%s\n' \
    '2026-12-03 01:00:00 Moving "/mnt/cache/./Backups/------/---.jpg"  to  "/mnt/user0/"' \
    '2026-12-03 01:00:01 Synchronizing  "/mnt/cache/./-------/-.txt"  to  "/mnt/user0/"' \
    '2026-12-03 01:00:02 Moving "/mnt/cache/-------/./-------/-"  to  "/mnt/user0/"' \
    '2026-12-03 01:00:03 Moving "/mnt/cache/./TV Shows/---/---.mkv"  to  "/mnt/user0/"')" \
    "$(cat "$T/zipped/PLUGIN/Logs/Mover_tuning_2026-12-03.log.txt" 2>&1)"
rm -rf /boot/config/shares

if [ "${AGE_MOVER_DEBUG:-0}" = 2 ]; then
    begin "the debug log's find command for a share with an ignored folder" filelistf yes filelistv "$T/skip.txt" movingThreshold 0
    mk cache 'sh/Private "x" [1]/in.txt' sh/a.txt
    echo '/mnt/user/sh/Private "x" [1]' >"$T/skip.txt"
    planned 'shareUseCache="yes"\nshareCachePool="cache"' 'keep on primary|/mnt/cache|none|sh/Private "x" [1]/*
keep on primary|/mnt/cache|none|sh/ ignored files
move from primary|/mnt/cache|/mnt/user0|sh/a.txt'
    cp "$T/plan.dlog" /mnt/user/logs/ca.mover.tuning/Mover_debug_2026-12-03.log
    mkdir -p /boot/config/shares && touch /boot/config/shares/sh.cfg
    timeout 120 "$PLUGIN/debug_mover" >"$T/debug.out" 2>&1
    packed=$(cat "$T/zipped/PLUGIN/Logs/Mover_debug_2026-12-03.log.txt" 2>&1)
    check "the package has it, its share kept and the ignored folder dashed" 1 \
        "$(grep -F 'Find cmd: "find" "/mnt/cache/sh" ' <<<"$packed" | grep -cE '"-path" "/mnt/cache/sh/-+" "-not" "-path" "/mnt/cache/sh/-+/-"')"
    check "no line of the log names the folder" 0 "$(grep -c Private <<<"$packed")"
    rm -rf /boot/config/shares /mnt/user/logs/ca.mover.tuning/Mover_debug_2026-12-03.log "$T/skip.txt"
fi

CASE='filelistv = " /mnt/user/My Files/skip.txt ": one path, spaces inside it and around it, as age_mover reads it'
cp "$PLUGIN/default.cfg" "$CFG"
sed -i 's|^filelistv=.*|filelistv=" /mnt/user/My Files/skip.txt "|' "$CFG"
mkdir -p "/mnt/user/My Files"
echo '/mnt/user/sh/keep.txt' >"/mnt/user/My Files/skip.txt"
rm -rf "$T/zipped"
timeout 120 "$PLUGIN/debug_mover" >"$T/debug.out" 2>&1
check "the skip file list's one line is in the package" 1 "$(grep -vc '^# Warning' "$T/zipped/PLUGIN/mover_ignore.txt" 2>&1)"
check "no skip file reported missing" 0 "$(grep -c '^# Warning' "$T/zipped/PLUGIN/mover_ignore.txt" 2>&1)"

# pid_case <case> <argv0>: debug_mover with the pid file naming a process of that name; mover_state.txt's stale-pid lines
pid_case() {
    CASE=$1
    bg "$2" sleep 30
    echo $! >/var/run/mover.pid
    timeout 120 "$PLUGIN/debug_mover" >"$T/debug.out" 2>&1
    STALE=$(grep "is not a mover" "$T/zipped/PLUGIN/mover_state.txt" 2>&1)
    kill $! 2>/dev/null
    wait $! 2>/dev/null
}
pid_case 'the pid file names a process that is no mover' sleep
check 'mover_state says the pid file is stale' "pid=$! is not a mover (reused pid, so the pid file is stale)" "$STALE"
pid_case 'the pid file names a running mover' mover
check 'mover_state says nothing of a stale pid file' '' "$STALE"

# hold_case <case> <argv0>: debug_mover with with_scripts' hold naming a process of that name; mover_state.txt's hold line
hold_case() {
    CASE=$1
    bg "$2" sleep 30
    echo $! >/var/run/mover.with_scripts.pid
    timeout 120 "$PLUGIN/debug_mover" >"$T/debug.out" 2>&1
    HOLD=$(grep -F mover.with_scripts.pid "$T/zipped/PLUGIN/mover_state.txt" 2>&1)
    kill $! 2>/dev/null
    wait $! 2>/dev/null
}
hold_case "with_scripts' hold names a running with_scripts" with_scripts
check "mover_state names the hold" "### /var/run/mover.with_scripts.pid: $!" "$HOLD"
hold_case "with_scripts' hold names a process that is no with_scripts" sleep
check "mover_state says the hold is stale" "### /var/run/mover.with_scripts.pid: $! (stale: no with_scripts runs with that pid)" "$HOLD"

STATE=$T/zipped/PLUGIN/mover_state.txt
check "with no watchdog state, mover_state names none" 0 "$(grep -c mover.watchdog "$STATE" 2>&1)"

CASE="the cache watchdog's hour after a stop, a pool it backs off from and one it does not"
at() { date -d "@$1" '+%F %T'; }
WATCHDOGFROM=/var/run/mover.watchdog_from watchdog_hold
next=$(($(date +%s) + 28800))
watchdog_set /var/run/mover.watchdog.cache "$next" 28800 yes 90 97 970000 1000000
from=$(watchdog_get /var/run/mover.watchdog.cache earlyfrom)
watchdog_set /var/run/mover.watchdog.fast "$next" 300 no 90
timeout 120 "$PLUGIN/debug_mover" >"$T/debug.out" 2>&1
check "mover_state gives all three, a date beside each time that is set" "$(printf '%s\n' \
    "### /var/run/mover.watchdog_from: the cache watchdog starts no run before $(at "$(stat -c %Y /var/run/mover.watchdog_from)")" \
    "### /var/run/mover.watchdog.cache" "next=\"$next\" ($(at "$next"))" 'cooldown="28800"' 'backoff="yes"' 'level="90"' 'after="97"' \
    'early="985000"' 'earlyby="15000"' "earlyfrom=\"$from\" ($(at "$from"))" \
    "### /var/run/mover.watchdog.fast" "next=\"$next\" ($(at "$next"))" 'cooldown="300"' 'backoff="no"' 'level="90"' 'after=""' 'early=""' \
    'earlyby=""' 'earlyfrom=""')" "$(sed -n '/mover.watchdog_from/,/^earlyfrom=""/p' "$STATE" 2>&1)"
now=$(sed -n 's/^### now: //p' "$STATE" 2>&1)
check "the time it was taken, to compare them with" yes "$([ "$(($(date +%s) - $(date -d "$now" +%s)))" -le 120 ] && echo yes || echo "$now")"

rm -rf /boot/config /boot/logs /mnt/user/logs /mnt/user/skip.txt "/mnt/user/My Files" /usr/local/emhttp/plugins/ca.mover.tuning/debug \
    "$T/zipped" "$T/bin/zip" "$T/ran" /var/run/mover.pid /var/run/mover.with_scripts.pid /var/run/mover.watchdog*
finish
