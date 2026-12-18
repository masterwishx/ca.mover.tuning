#!/bin/bash
# shellcheck disable=SC1091,SC2016 # cfg.sh is the plugin's own; the $ in PHP code is literal
# The config lock: an Apply (Unraid's update.php, tests/pages/update.sh, with the shipped cfgKeys.php) and cfg_set, as a run
# writes the config, each wait for the other's write instead of writing over it. Needs php and flock.
cd "$(dirname "$0")/../.." || exit 2
PLUGIN=$(pwd -P)/source/ca.mover.tuning/usr/local/emhttp/plugins/ca.mover.tuning
for c in php flock; do
    command -v "$c" >/dev/null || { echo "test_cfg_lock.sh: $c is missing" >&2; exit 2; }
done
. "$PLUGIN/cfg.sh" || exit 2
T=$(mktemp -d) || exit 2
trap 'touch "$T"/release; wait; rm -rf "$T"' EXIT
export MT_CFG_LOCK=$T/cfg.lock
CHECKS=0 FAILS=0
result() {
    CHECKS=$((CHECKS + 1))
    if [ "$2" = "$3" ]; then
        echo "ok - $1"
    else
        FAILS=$((FAILS + 1))
        echo "not ok - $1: got [$2], wanted [$3]"
    fi
}
# the system's logger: records the plugin's syslog lines
mkdir "$T/bin" || exit 2
printf '#!/bin/sh\nprintf "%%s\\n" "$*" >>"%s/syslog"\n' "$T" >"$T/bin/logger" && chmod +x "$T/bin/logger" || exit 2
# update.php's docroot: the shipped cfgKeys.php and cfg.php, and Unraid's notify script, one line per notification
DOCROOT=$(cd "$T" && pwd -P)/emhttp
mkdir -p "$DOCROOT/plugins/ca.mover.tuning" "$DOCROOT/webGui/scripts" || exit 2
cp "$PLUGIN/cfgKeys.php" "$PLUGIN/cfg.php" "$DOCROOT/plugins/ca.mover.tuning/" || exit 2
printf '#!/bin/sh\nprintf "%%s\\n" "$*" >>"%s/notified"\n' "$T" >"$DOCROOT/webGui/scripts/notify" &&
    chmod +x "$DOCROOT/webGui/scripts/notify" || exit 2
# apply [NAME VALUE]...: one Apply of a settings form on $T/c.cfg, posting those
apply() {
    PATH="$T/bin:$PATH" bash tests/pages/update.sh "$DOCROOT" "$T/c.cfg" "$@" 2>>"$T/stderr"
}
# wait_for FILE: until FILE is there, 10 seconds at most
wait_for() {
    local i
    for ((i = 0; i < 100; i++)); do
        [ -e "$1" ] && return 0
        sleep 0.1
    done
    return 1
}
# hold: another process takes the lock and keeps it until $T/release is there
hold() {
    (
        exec 9>>"$MT_CFG_LOCK" && flock 9 && touch "$T/held" || exit
        for ((i = 0; i < 300; i++)); do
            [ -e "$T/release" ] && exit
            sleep 0.1
        done
    ) &
    wait_for "$T/held"
}
# running PID: whether PID has not ended yet
running() {
    kill -0 "$1" 2>/dev/null && echo running || echo ended
}

printf 'age="yes"\nlastCacheSync="1"\n' >"$T/c.cfg"
mkdir "$T/p1"
UPDATE_PAUSE=$T/p1 apply age no &
APPLY=$!
wait_for "$T/p1/ready"
cfg_set "$T/c.cfg" lastCacheSync 2 2>"$T/set.err" &
SET=$!
sleep 1
result 'an Apply that has read the config: a run'"'"'s cfg_set waits' "$(running "$SET") $(cat "$T/c.cfg")" \
    "$(printf 'running age="yes"\nlastCacheSync="1"')"
touch "$T/p1/go"
wait "$APPLY"
wait "$SET"
result 'an Apply that has read the config: then cfg_set, both changes kept' "$? $(cat "$T/c.cfg")" \
    "$(printf '0 age="no"\nlastCacheSync="2"')"

# mv, that cfg_set renames its copy in with: after cfg_set has read the config, waits for go, as on a slow flash
printf 'age="yes"\nlastCacheSync="1"\n' >"$T/c.cfg"
mkdir "$T/p2" "$T/slow"
printf '#!/bin/sh\ntouch %q/ready\ni=0\nwhile [ ! -e %q/go ] && [ $i -lt 300 ]; do sleep 0.1; i=$((i + 1)); done\nexec %q "$@"\n' \
    "$T/p2" "$T/p2" "$(command -v mv)" >"$T/slow/mv" && chmod +x "$T/slow/mv" || exit 2
(PATH="$T/slow:$PATH" cfg_set "$T/c.cfg" lastCacheSync 2) 2>"$T/set.err" &
SET=$!
wait_for "$T/p2/ready"
apply age no &
APPLY=$!
sleep 1
result 'a run'"'"'s cfg_set that has read the config: an Apply waits' "$(running "$APPLY") $(cat "$T/c.cfg")" \
    "$(printf 'running age="yes"\nlastCacheSync="1"')"
touch "$T/p2/go"
wait "$SET"
SET_RC=$?
wait "$APPLY"
result 'a run'"'"'s cfg_set that has read the config: then the Apply, both changes kept' "$SET_RC $(cat "$T/c.cfg")" \
    "$(printf '0 age="no"\nlastCacheSync="2"')"

result 'an Apply that saves sends no notification' "$(cat "$T/notified" 2>/dev/null)" ''
printf 'age="yes"\n' >"$T/c.cfg"
: >"$T/syslog"
hold
apply age no &
APPLY=$!
cfg_set "$T/c.cfg" age maybe 2>"$T/set.err"
SET_RC=$?
wait "$APPLY"
touch "$T/release"
wait
rm -f "$T/held" "$T/release"
result 'a lock taken for 10 seconds: the Apply saves nothing, and cfg_set writes nothing' "$(cat "$T/c.cfg")" 'age="yes"'
result 'a lock taken for 10 seconds: the syslog line' "$(cat "$T/syslog")" \
    "-t move Error: the config lock $MT_CFG_LOCK could not be taken within 10 seconds, so the settings were not saved."
result 'a lock taken for 10 seconds: the notification' "$(cat "$T/notified")" \
    "-s Mover Tuning Notification -d Error: the config lock $MT_CFG_LOCK could not be taken within 10 seconds, so the settings were not saved. -i warning -l /Settings/Scheduler"
result "a lock taken for 10 seconds: cfg_set's status and reason" "$SET_RC $(cat "$T/set.err")" \
    "1 cfg_locked: the config lock $MT_CFG_LOCK could not be taken within 10 seconds"

: >"$T/syslog"
rm -f "$T/notified"
MT_CFG_LOCK=$T/none/cfg.lock apply age no
result 'a lock that cannot be opened: the Apply saves nothing' "$(cat "$T/c.cfg")" 'age="yes"'
result 'a lock that cannot be opened: the syslog line' "$(cat "$T/syslog")" \
    "-t move Error: the config lock $T/none/cfg.lock cannot be opened, so the settings were not saved."
result 'a lock that cannot be opened: the notification' "$(cat "$T/notified")" \
    "-s Mover Tuning Notification -d Error: the config lock $T/none/cfg.lock cannot be opened, so the settings were not saved. -i warning -l /Settings/Scheduler"
MT_CFG_LOCK=$T/none/cfg.lock cfg_set "$T/c.cfg" age no 2>"$T/set.err"
result "a lock that cannot be opened: cfg_set's status and reason, and the config" "$? $(cat "$T/set.err") $(cat "$T/c.cfg")" \
    "1 cfg_locked: the config lock $T/none/cfg.lock cannot be opened age=\"yes\""

printf 'k="yes"\n' >"$T/c.cfg"
cfg_set "$T/c.cfg" k no run-once
result 'cfg_set only while KEY reads OLD: changed since, nothing written' "$? $(cat "$T/c.cfg")" '2 k="yes"'
printf 'k="run-once"\n' >"$T/c.cfg"
cfg_set "$T/c.cfg" k no run-once
result 'cfg_set only while KEY reads OLD: still OLD, written' "$? $(cat "$T/c.cfg")" '0 k="no"'

# PHP takes the lock, starts a process that outlives it, and ends: the lock goes with PHP ('e'), as for update.php's #command
php -r 'require $argv[1]; $l = mt_cfg_lock(); echo $l === false ? "not taken" : "taken"; exec("sleep 3 >/dev/null 2>&1 &");' \
    "$PLUGIN/cfg.php" >"$T/php.out"
flock -n "$MT_CFG_LOCK" true && FREE=free || FREE=held
result 'a process started under the PHP lock does not keep it' "$(cat "$T/php.out") $FREE" 'taken free'

# MT_CFG_LOCK unset: each side opens /var/run's lock, which a plain user cannot
if [ ! -w /var/run ]; then
    (unset MT_CFG_LOCK && cfg_locked true) 2>"$T/set.err"
    result "MT_CFG_LOCK unset: cfg.sh's lock" "$? $(cat "$T/set.err")" \
        '1 cfg_locked: the config lock /var/run/ca.mover.tuning.cfg.lock cannot be opened'
    result "MT_CFG_LOCK unset: cfg.php's lock" \
        "$(env -u MT_CFG_LOCK php -r 'require $argv[1]; var_export(mt_cfg_lock($e)); echo " $e";' "$PLUGIN/cfg.php")" \
        'false the config lock /var/run/ca.mover.tuning.cfg.lock cannot be opened'
fi
result "cfg.sh's lock is cfg.php's" "$CFG_LOCK_FILE" "$(php -r 'require $argv[1]; echo MT_CFG_LOCK;' "$PLUGIN/cfg.php")"
# the plg's post-install edits of a config (the saved one, an override) in place: each a cfg_locked sed, or in a function
# that runs only as cfg_locked FUNCTION
PLG=$(cat plugins/ca.mover.tuning.plg)
while read -r fn; do
    grep -E "(^|[^A-Za-z])$fn([^A-Za-z(]|\$)" <<<"$PLG" | grep -vq "cfg_locked $fn" || PLG=$(sed "/^$fn() {/,/^}/d" <<<"$PLG")
done < <(grep -oE 'cfg_locked [A-Za-z]+' <<<"$PLG" | awk '$2 != "sed" { print $2 }' | sort -u)
EDITS=$(grep -E 'sed .*(-i|"-i")' <<<"$PLG" | grep -E '"\$(config_file|f)"')
result "the plg's in-place config edits take the lock" "$(grep -vcE '^ *cfg_locked sed ' <<<"$EDITS") of $(wc -l <<<"$EDITS")" \
    "0 of 2"
result 'cfgKeys.php and cfg.php raised no PHP warning' "$(grep -E 'cfg(Keys)?\.php' "$T/stderr")" ''
echo "# test_cfg_lock.sh: $((CHECKS - FAILS)) of $CHECKS checks passed"
[ "$FAILS" = 0 ]
