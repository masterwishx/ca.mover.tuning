#!/bin/bash
# shellcheck disable=SC2034
. "$(dirname "$0")/lib.sh"
if ! awk '$5 ~ "^/(usr|var)/local(/|$)" || $5 ~ "^/(usr|var)$" { exit 1 }' /proc/self/mountinfo; then
    echo "test_watchdog.sh writes Unraid's paths and one is a mount here: start it with tests/age_mover/run.sh" >&2
    exit 2
fi

begin "watchdog early retry level"
check "after 50% it waits for 55%" 55 "$(watchdog_early_level 50)"
check "after 94% it waits for 99%" 99 "$(watchdog_early_level 94)"
check "after 97% it waits for 99%, not 102%" 99 "$(watchdog_early_level 97)"
check "after 98% it waits for 99%" 99 "$(watchdog_early_level 98)"
check "after 99% there is no early retry" "" "$(watchdog_early_level 99)"
check "after 100% there is no early retry" "" "$(watchdog_early_level 100)"
watchdog_early_level 100
check "after 100% it returns 1, so the early branch is skipped" 1 "$?"

MOVER_PHP=/usr/local/emhttp/plugins/ca.mover.tuning/mover.php
mkdir -p "${MOVER_PHP%/*}" /var/local/emhttp "$T/shares"
cat >"$MOVER_PHP" <<'EOF'
#!/bin/bash
echo $$ >"$PIDFILE"
echo run >>"$WD_RUNS"
for f in "$WD_USAGE_AFTER".*; do
    [ -e "$f" ] && mv -f "$f" "$WD_USAGE.${f##*.}"
done
sleep 0.3
rm -f "$PIDFILE"
EOF
chmod 755 "$MOVER_PHP"
cat >"$T/bin/logger" <<EOF
#!/bin/bash
printf '%s\n' "\${@: -1}" >>"$T/syslog"
EOF
chmod 755 "$T/bin/logger"
echo 'mdState="STARTED"' >/var/local/emhttp/var.ini

export PIDFILE WD_RUNS=$T/wd_runs WD_USAGE=$T/wd_usage WD_USAGE_AFTER=$T/wd_usage_after
WATCHDOGSTAMP=$T/wd CFGPATH=$T/shares LOGLEVEL=1
pool_usage() { POOLPCTUSED=$(cat "$WD_USAGE.$1"); }
usage() { echo "$2" >"$WD_USAGE.$1"; }
usage_after_run() { echo "$2" >"$WD_USAGE_AFTER.$1"; }
share_on() { printf 'shareUseCache="yes"\nshareCachePool="%s"\n' "$1" >"$T/shares/$1.cfg"; }
backing_off() { watchdog_set "$WATCHDOGSTAMP.$1" $(($(date +%s) + $2)) "$3" yes "$4" 90; }
state() { watchdog_get "$WATCHDOGSTAMP.$1" "$2"; }
runs() { if [ -f "$WD_RUNS" ]; then wc -l <"$WD_RUNS"; else echo 0; fi; }
check_watchdog() { rm -f "$WD_RUNS" "$T/syslog"; (watchdog) >/dev/null 2>&1; }
syslog_count() { cat "$T/syslog" 2>/dev/null | grep -cF -- "$1"; }
syslog_has() { check "syslog has: $1" 1 "$(syslog_count "$1" | sed 's/^[1-9][0-9]*$/1/')"; }
syslog_lacks() { check "syslog lacks: $1" 0 "$(syslog_count "$1")"; }
watchdog_case() {
    begin "$1" watchdog yes watchdogThreshold 90 notify no testmode "${2:-no}"
    rm -f "$WATCHDOGSTAMP".* "$WD_USAGE".* "$WD_USAGE_AFTER".* "$T/shares"/*.cfg "$PIDFILE"
    mkdir -p /mnt/other
}

watchdog_case "a pool backing off from 97% retries early at 99%"
share_on cache
backing_off cache 3600 28800 97
usage cache 99
check_watchdog
check "one run started" 1 "$(runs)"
check "the run left 99%" 99 "$(state cache after)"
check "the cooldown doubled" 57600 "$(state cache cooldown)"
syslog_has "Cache watchdog: cache is still at 99% after the run, so what is left cannot be moved now. Next try in 16 h."
syslog_lacks "or sooner"

watchdog_case "a pool backing off from 97% waits at 98%"
share_on cache
backing_off cache 3600 28800 97
usage cache 98
check_watchdog
check "no run started" 0 "$(runs)"

watchdog_case "a pool left at 99% stays on its cooldown at 100%"
share_on cache
backing_off cache 3600 28800 99
usage cache 100
check_watchdog
check "no run started" 0 "$(runs)"

watchdog_case "a run that leaves 97% names 99% as the early level"
share_on cache
usage cache 97
check_watchdog
check "one run started" 1 "$(runs)"
check "the pool backs off" yes "$(state cache backoff)"
syslog_has "Cache watchdog: cache is still at 97% after the run, so what is left cannot be moved now. Next try in 2 h, or sooner if it reaches 99%."

watchdog_case "a test-mode early retry is not repeated at the same usage" yes
share_on cache
backing_off cache 3600 28800 97
usage cache 99
check_watchdog
check "one dry run started" 1 "$(runs)"
check "the dry run's 99% is the new baseline" 99 "$(state cache after)"
check "the cooldown is kept" 28800 "$(state cache cooldown)"
check_watchdog
check "no second dry run at 99%" 0 "$(runs)"

watchdog_case "a run started for one pool refreshes the baseline of another that is backing off"
share_on cache
share_on other
usage cache 95
backing_off other 3600 28800 97
usage other 98
usage_after_run other 99
next=$(state other next)
check_watchdog
check "one run started, for cache" 1 "$(runs)"
check "other's baseline is what the run left" 99 "$(state other after)"
check "other keeps its next try" "$next" "$(state other next)"
check "other keeps its cooldown" 28800 "$(state other cooldown)"
usage cache 50
check_watchdog
check "other at 99% does not start an early run" 0 "$(runs)"

rm -f "$MOVER_PHP" "$T/bin/logger" /var/local/emhttp/var.ini
finish
