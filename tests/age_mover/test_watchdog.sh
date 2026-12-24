#!/bin/bash
# shellcheck disable=SC2034
. "$(dirname "$0")/lib.sh"
unraid_paths
PHP=${MT_PHP:-$(command -v php)}
[ -n "$PHP" ] || { echo "test_watchdog.sh: php is missing" >&2; exit 2; }

# T outlives a run: a temporary state an earlier run left must not fail this one
rm -f "$T"/.wd*
leftovers() { local f; for f in "$1"/.wd*; do [ -e "$f" ] && echo "$f"; done; }
# a 2 TB pool; bytes <per mille>
WD_SIZE=2000000000000
bytes() { echo $(($1 * WD_SIZE / 1000)); }

begin "watchdog early level"
check "a pool left at 50% tries again at 55%, as 5% of the pool is less than half its free space" \
    "$(bytes 550)" "$(watchdog_early_bytes "$(bytes 500)" $WD_SIZE)"
check "a pool left at 97% tries again at 98.5%, half its free space" "$(bytes 985)" "$(watchdog_early_bytes "$(bytes 970)" $WD_SIZE)"
check "a pool left at 99% tries again at 99.5%, before it is full" "$(bytes 995)" "$(watchdog_early_bytes "$(bytes 990)" $WD_SIZE)"
check "a full pool has no early level" "" "$(watchdog_early_bytes $WD_SIZE $WD_SIZE)"
watchdog_early_bytes $((WD_SIZE - 1)) $WD_SIZE
check "a pool 1 byte short of full has none either, and the call fails" 1 "$?"
f=$T/wd_unit
watchdog_set "$f" 1 3600 yes 90 97 "$(bytes 970)" $WD_SIZE
check "a run that leaves 97% keeps 97%, the early level and the bytes to go" "97 $(bytes 985) 30000000000" \
    "$(watchdog_get "$f" after) $(watchdog_get "$f" early) $(watchdog_get "$f" earlyby)"
check "no bytes used read: the state is written without an error" "" "$(watchdog_set "$f" 2 3600 yes 90 97 "" $WD_SIZE 2>&1)"
check "and keeps what the last run left" "2 97 30000000000" "$(watchdog_get "$f" next) $(watchdog_get "$f" after) $(watchdog_get "$f" earlyby)"
check "a pool size of 0: the state is written without an error" "" "$(watchdog_set "$f" 3 3600 yes 90 97 5 0 2>&1)"
check "and keeps what the last run left" "3 97 30000000000" "$(watchdog_get "$f" next) $(watchdog_get "$f" after) $(watchdog_get "$f" earlyby)"
ino=$(stat -c %i "$f")
watchdog_set "$f" 4 3600 yes 90 100 $WD_SIZE $WD_SIZE
check "a rewrite renames a new file over the state, so a reader sees the old or the new state whole" yes \
    "$([ "$(stat -c %i "$f")" != "$ino" ] && echo yes || echo no)"
check "no temporary file is left beside it" "" "$(leftovers "$T")"
check "a run that leaves the pool full sets no early level" "100||" \
    "$(watchdog_get "$f" after)|$(watchdog_get "$f" early)|$(watchdog_get "$f" earlyby)"

MOVER_PHP=/usr/local/emhttp/plugins/ca.mover.tuning/mover.php
mkdir -p "${MOVER_PHP%/*}" /var/local/emhttp "$T/shares"
cat >"$MOVER_PHP" <<'EOF'
#!/bin/bash
echo $$ >"$PIDFILE"
echo run >>"$WD_RUNS"
[ -z "$WD_STOP" ] || watchdog_hold
for f in "$WD_USAGE_AFTER".*; do
    [ -e "$f" ] && mv -f "$f" "$WD_USAGE.${f##*.}"
done
# waits for the first due pool's line only: a case that reads during_run has one due pool
for i in $(seq 50); do
    grep -qs "Starting Mover Tuning" "$WD_SYSLOG" && break
    sleep 0.1
done
for f in "$WD_STAMP".*; do
    [ -e "$f" ] && cp "$f" "$WD_DURING.${f##*.}"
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

WATCHDOGSTAMP=$T/wd CFGPATH=$T/shares LOGLEVEL=1
# WD_STOP=1: a stop ends the run mover.php starts
export -f watchdog_hold
export WATCHDOGFROM WD_STOP=""
export PIDFILE WD_RUNS=$T/wd_runs WD_USAGE=$T/wd_usage WD_USAGE_AFTER=$T/wd_usage_after WD_STAMP=$WATCHDOGSTAMP \
    WD_DURING=$T/wd_during WD_SYSLOG=$T/syslog
# usage in per mille; the % is rounded up, as df rounds it
pool_usage() { read -r POOLPCTUSED POOLBYTEUSED POOLSIZE <"$WD_USAGE.$1"; }
pool_at() { echo "$((($2 + 9) / 10)) $(bytes "$2") $WD_SIZE" >"$WD_USAGE.$1"; }
run_leaves() { echo "$((($2 + 9) / 10)) $(bytes "$2") $WD_SIZE" >"$WD_USAGE_AFTER.$1"; }
share_on() { printf 'shareUseCache="yes"\nshareCachePool="%s"\n' "$1" >"$T/shares/$1.cfg"; }
# backing_off <pool> <per mille the last run left> <cooldown>: next try in an hour
backing_off() {
    watchdog_set "$WATCHDOGSTAMP.$1" $(($(date +%s) + 3600)) "$3" yes 90 $((($2 + 9) / 10)) "$(bytes "$2")" $WD_SIZE
}
hour_passed() { sed -i "s/^earlyfrom=.*/earlyfrom=\"$(($(date +%s) - 1))\"/" "$WATCHDOGSTAMP.$1"; }
state_of() { watchdog_get "$WATCHDOGSTAMP.$1" "$2"; }
during_run() { watchdog_get "$WD_DURING.$1" "$2"; }
at_least() { if [ "$2" -ge "$1" ]; then echo yes; else echo "no: $2 < $1"; fi; }
runs() { if [ -f "$WD_RUNS" ]; then wc -l <"$WD_RUNS"; else echo 0; fi; }
check_watchdog() { rm -f "$WD_RUNS" "$T/syslog" "$WD_DURING".*; (watchdog) >/dev/null 2>&1; }
syslog_count() { cat "$T/syslog" 2>/dev/null | grep -cF -- "$1"; }
syslog_has() { check "syslog has: $1" 1 "$(syslog_count "$1" | sed 's/^[1-9][0-9]*$/1/')"; }
syslog_lacks() { check "syslog lacks: $1" 0 "$(syslog_count "$1")"; }
# watchdog_case <case> [testmode [key value]...]
watchdog_case() {
    local name=$1 testmode=${2:-no}
    shift $(($# < 2 ? $# : 2))
    begin "$name" watchdog yes watchdogThreshold 90 notify no testmode "$testmode" "$@"
    rm -f "$WATCHDOGSTAMP".* "$WATCHDOGFROM" "$WD_USAGE".* "$WD_USAGE_AFTER".* "$WD_DURING".* "$T/shares"/*.cfg \
        "$MOVERTUNING_OVERRIDE_CFGFOLDER"/*.cfg "$PIDFILE"
    mkdir -p /mnt/other
}

watchdog_case "a run that leaves 97% backs off and tries again at 98.5%, an hour or more later"
share_on cache
pool_at cache 970
check_watchdog
check "one run started" 1 "$(runs)"
check "the pool backs off" yes "$(state_of cache backoff)"
syslog_has "Cache watchdog: cache is still at 97% after the run, so what is left cannot be moved now. Next try in 2 h, or sooner once it holds 28GiB more."
pool_at cache 985
check_watchdog
check "within the hour, no run at 98.5%" 0 "$(runs)"
hour_passed cache
from=$(state_of cache earlyfrom)
pool_at cache 984
check_watchdog
check "after the hour, no run at 98.4%" 0 "$(runs)"
pool_at cache 985
check_watchdog
check "after the hour, a run at 98.5%" 1 "$(runs)"
check "during that run the page still reads what the last run left" "97 30000000000 $from" \
    "$(during_run cache after) $(during_run cache earlyby) $(during_run cache earlyfrom)"
check "the cooldown doubled" 14400 "$(state_of cache cooldown)"
check "the next early level is half the free space this run left" 15000000000 "$(state_of cache earlyby)"

watchdog_case "a run that a stop ended: the pool does not back off, and no run starts for an hour, though the pool's own hour is over"
share_on cache
pool_at cache 970
WD_STOP=1 check_watchdog
check "one run started" 1 "$(runs)"
check "the pool does not back off" no "$(state_of cache backoff)"
syslog_has "Cache watchdog: the run was stopped, so the watchdog starts no other before $(date -r "$WATCHDOGFROM" +%H:%M)."
syslog_lacks "cannot be moved now"
rm -f "$WATCHDOGSTAMP.cache"
check_watchdog
check "within the hour, no run" 0 "$(runs)"
check "and the syslog says nothing" "" "$(cat "$T/syslog" 2>/dev/null)"
touch -d '1 second ago' "$WATCHDOGFROM"
check_watchdog
check "after the hour, a run" 1 "$(runs)"
check "which backs the pool off, as no stop ended it" yes "$(state_of cache backoff)"

watchdog_case "a stop ends the early run of a pool that backs off: its cooldown is not doubled"
share_on cache
backing_off cache 970 28800
hour_passed cache
pool_at cache 985
WD_STOP=1 check_watchdog
check "one run started" 1 "$(runs)"
check "it backs off with the same cooldown, from what the run left" "yes 28800 99 15000000000" \
    "$(state_of cache backoff) $(state_of cache cooldown) $(state_of cache after) $(state_of cache earlyby)"

watchdog_case "a pool left at 99.0% tries again before it is full"
share_on cache
backing_off cache 990 28800
hour_passed cache
pool_at cache 994
check_watchdog
check "no run at 99.4%" 0 "$(runs)"
pool_at cache 995
check_watchdog
check "a run at 99.5%" 1 "$(runs)"

watchdog_case "a run that leaves the pool full has no early level"
share_on cache
pool_at cache 1000
check_watchdog
check "one run started" 1 "$(runs)"
check "no early level" "" "$(state_of cache earlyby)"
syslog_has "Cache watchdog: cache is still at 100% after the run, so what is left cannot be moved now. Next try in 2 h."
syslog_lacks "or sooner"
hour_passed cache
check_watchdog
check "an hour later it waits for its cooldown" 0 "$(runs)"

watchdog_case "a test-mode dry run takes a new baseline and starts the hour again" yes
share_on cache
backing_off cache 970 28800
hour_passed cache
pool_at cache 985
t0=$(date +%s)
check_watchdog
check "one dry run started" 1 "$(runs)"
check "the dry run's usage is the new baseline" "99 15000000000" "$(state_of cache after) $(state_of cache earlyby)"
check "the cooldown is not doubled" 28800 "$(state_of cache cooldown)"
check "the next try is a cooldown after the dry run started, as for any pool a run starts for" yes \
    "$(at_least $((t0 + 28800)) "$(state_of cache next)")"
check_watchdog
check "no second dry run at 98.5%" 0 "$(runs)"
pool_at cache 993
check_watchdog
check "no dry run at the new early level within the hour" 0 "$(runs)"

watchdog_case "a run started for one pool gives another that is backing off a new baseline"
share_on cache
share_on other
pool_at cache 950
backing_off other 970 28800
hour_passed other
pool_at other 980
run_leaves other 990
next=$(state_of other next)
check_watchdog
check "one run started, for cache" 1 "$(runs)"
check "other's baseline is what the run left" "99 10000000000" "$(state_of other after) $(state_of other earlyby)"
check "other keeps its cooldown" 28800 "$(state_of other cooldown)"
check "other keeps its next try" "$next" "$(state_of other next)"
pool_at cache 500
pool_at other 995
check_watchdog
check "other at its early level waits out the hour from that run" 0 "$(runs)"

watchdog_case "a run started for one pool starts the hour again for another it cannot measure after the run"
share_on cache
share_on other
pool_at cache 950
backing_off other 970 28800
hour_passed other
pool_at other 980
# what pool_usage reads when zfs list or df prints nothing
: >"$WD_USAGE_AFTER.other"
check_watchdog
check "one run started, for cache" 1 "$(runs)"
check "other keeps its baseline" "97 30000000000" "$(state_of other after) $(state_of other earlyby)"
pool_at cache 500
pool_at other 995
check_watchdog
check "other at its early level waits out the hour from that run" 0 "$(runs)"

watchdog_case "a pool backing off that its own early run cannot measure after the run keeps backing off"
share_on cache
backing_off cache 970 28800
hour_passed cache
pool_at cache 985
: >"$WD_USAGE_AFTER.cache"
t0=$(date +%s)
check_watchdog
check "one run started" 1 "$(runs)"
check "it keeps backing off, with its cooldown and baseline" "yes 28800 97 30000000000" \
    "$(state_of cache backoff) $(state_of cache cooldown) $(state_of cache after) $(state_of cache earlyby)"
check "its next try is a cooldown after the run started" yes "$(at_least $((t0 + 28800)) "$(state_of cache next)")"
pool_at cache 990
check_watchdog
check "at its early level again, it waits out the hour from that run" 0 "$(runs)"

watchdog_case "a run started for one pool ends the backoff of another it takes under its level"
share_on cache
share_on other
pool_at cache 950
backing_off other 970 28800
pool_at other 980
run_leaves other 800
check_watchdog
check "one run started, for cache" 1 "$(runs)"
check "other's state is gone, so the page shows no backoff" "" "$(ls "$WATCHDOGSTAMP.other" 2>/dev/null)"

watchdog_case "a pool backing off in a state from before early levels in bytes gets a run that measures it"
share_on cache
printf 'next="%s"\ncooldown="86400"\nbackoff="yes"\nafter="97"\nlevel="90"\n' $(($(date +%s) + 86400)) >"$WATCHDOGSTAMP.cache"
pool_at cache 970
check_watchdog
check "one run started" 1 "$(runs)"
check "the state now has the early level" "97 30000000000" "$(state_of cache after) $(state_of cache earlyby)"

watchdog_case "a hand-edited trigger level of 08 is 8%, so the moving threshold of 85% counts" no watchdogThreshold 08
share_on cache
pool_at cache 870
check_watchdog
check "a run at 87%" 1 "$(runs)"

watchdog_case "a hand-edited trigger level over 100% reads as unset: 90%" no watchdogThreshold 101
share_on cache
pool_at cache 950
check_watchdog
check "a run at 95%" 1 "$(runs)"

watchdog_case "a hand-edited moving threshold of 08 is 8%, so the trigger level of 90% counts" no movingThreshold 08
share_on cache
pool_at cache 950
check_watchdog
check "a run at 95%" 1 "$(runs)"

watchdog_case "a share's own moving threshold over 100% reads as unset: the global 85%, so the trigger level of 90% counts"
share_on cache
mkdir -p "$MOVERTUNING_OVERRIDE_CFGFOLDER"
printf '%s\n' 'moverOverride="yes"' 'movingThreshold="101"' >"$MOVERTUNING_OVERRIDE_CFGFOLDER/cache.cfg"
pool_at cache 950
check_watchdog
check "a run at 95%" 1 "$(runs)"
rm -f "$MOVERTUNING_OVERRIDE_CFGFOLDER/cache.cfg"

# hand-edited settings: an unquoted value, spaces around a key
watchdog_case "an unquoted watchdog=yes is on"
sed -i 's/^watchdog=.*/watchdog=yes/' "$T/cfg"
share_on cache
pool_at cache 950
check_watchdog
check "a run at 95%" 1 "$(runs)"

watchdog_case "a spaced trigger level of 50% counts, so the moving threshold of 85% is the level"
sed -i 's/^watchdogThreshold=.*/watchdogThreshold = "50"/' "$T/cfg"
share_on cache
pool_at cache 870
check_watchdog
check "a run at 87%" 1 "$(runs)"

watchdog_case "a spaced moving threshold of 70% counts under a trigger level of 8%" no watchdogThreshold 08
sed -i 's/^movingThreshold=.*/movingThreshold = "70"/' "$T/cfg"
share_on cache
pool_at cache 750
check_watchdog
check "a run at 75%" 1 "$(runs)"

watchdog_case "a share's spaced override with its own moving threshold of 70% counts under a trigger level of 8%" no \
    watchdogThreshold 08
share_on cache
mkdir -p "$MOVERTUNING_OVERRIDE_CFGFOLDER"
printf '%s\n' 'moverOverride = "yes"' ' movingThreshold="70"' >"$MOVERTUNING_OVERRIDE_CFGFOLDER/cache.cfg"
pool_at cache 750
check_watchdog
check "a run at 75%" 1 "$(runs)"
rm -f "$MOVERTUNING_OVERRIDE_CFGFOLDER/cache.cfg"

watchdog_case "a share whose override cannot be read does not count, as the run leaves it out"
share_on cache
mkdir -p "$MOVERTUNING_OVERRIDE_CFGFOLDER"
ln -sfn /proc/self/mem "$MOVERTUNING_OVERRIDE_CFGFOLDER/cache.cfg"
pool_at cache 950
check_watchdog
check "no run at 95%" 0 "$(runs)"
printf '%s\n' 'shareUseCache="yes"' 'shareCachePool="cache"' >"$T/shares/sh.cfg"
check_watchdog
check "a share beside it on the pool still counts: a run at 95%" 1 "$(runs)"
rm -f "$MOVERTUNING_OVERRIDE_CFGFOLDER/cache.cfg"

watchdog_case "a share whose override holds no settings does not count, as the run leaves it out"
share_on cache
mkdir -p "$MOVERTUNING_OVERRIDE_CFGFOLDER"
: >"$MOVERTUNING_OVERRIDE_CFGFOLDER/cache.cfg"
pool_at cache 950
check_watchdog
check "no run at 95%" 0 "$(runs)"
rm -f "$MOVERTUNING_OVERRIDE_CFGFOLDER/cache.cfg"

watchdog_case 'a test-mode dry run with a spaced testmode = "yes" does not double the cooldown'
sed -i 's/^testmode=.*/testmode = "yes"/' "$T/cfg"
share_on cache
backing_off cache 970 28800
hour_passed cache
pool_at cache 985
check_watchdog
check "one dry run started" 1 "$(runs)"
check "the cooldown is not doubled" 28800 "$(state_of cache cooldown)"

watchdog_case 'a spaced notify = "no" sends no notice for the run it starts'
sed -i 's/^notify=.*/notify = "no"/' "$T/cfg"
share_on cache
pool_at cache 950
check_watchdog
check "a run at 95%" 1 "$(runs)"
notices ""

watchdog_case 'a spaced notify = "no" sends no notice for the paused run it resumes'
sed -i 's/^notify=.*/notify = "no"/' "$T/cfg"
share_on cache
pool_at cache 950
bg age_mover sleep 60
paused=$!
echo "$paused" >"$PIDFILE"
echo "$paused" >"$PAUSEFILE"
echo "$paused 0" >"$MOVINGFILE"
check_watchdog
syslog_has "Resuming the paused Mover Tuning run."
check "no new run" 0 "$(runs)"
notices ""
kill "$paused"
wait "$paused" 2>/dev/null
rm -f "$PIDFILE" "$PAUSEFILE" "$MOVINGFILE"

watchdog_case "a pid file a killed run left, its pid now another program's: a run starts"
share_on cache
pool_at cache 950
bg sleep sleep 60
stale=$!
echo "$stale" >"$PIDFILE"
check_watchdog
check "a run at 95%" 1 "$(runs)"
syslog_has "Starting Mover Tuning."
kill "$stale"
wait "$stale" 2>/dev/null
rm -f "$PIDFILE"

# with_scripts holds the moves between its steps, where no pid file is there
watchdog_case "with_scripts' hold, no pid file: no run, and the syslog says nothing"
share_on cache
pool_at cache 950
bg with_scripts sleep 60
holder=$!
echo "$holder" >"$SCRIPTS_PIDFILE"
check_watchdog
check "no run" 0 "$(runs)"
check "the syslog says nothing" "" "$(cat "$T/syslog" 2>/dev/null)"

watchdog_case "with_scripts' hold and its paused run: the run is resumed"
share_on cache
pool_at cache 950
bg age_mover sleep 60
paused=$!
echo "$paused" >"$PIDFILE"
echo "$paused" >"$PAUSEFILE"
echo "$paused 0" >"$MOVINGFILE"
check_watchdog
syslog_has "Resuming the paused Mover Tuning run."
check "no new run" 0 "$(runs)"
kill "$paused" "$holder"
wait "$paused" "$holder" 2>/dev/null
rm -f "$PIDFILE" "$PAUSEFILE" "$MOVINGFILE" "$SCRIPTS_PIDFILE"

watchdog_case "with_scripts' hold beside a pid file a killed run left, its pid now another program's: no run, and the syslog says nothing"
share_on cache
pool_at cache 950
bg with_scripts sleep 60
holder=$!
echo "$holder" >"$SCRIPTS_PIDFILE"
bg sleep sleep 60
stale=$!
echo "$stale" >"$PIDFILE"
check_watchdog
check "no run" 0 "$(runs)"
check "the syslog says nothing" "" "$(cat "$T/syslog" 2>/dev/null)"
kill "$stale" "$holder"
wait "$stale" "$holder" 2>/dev/null
rm -f "$PIDFILE" "$SCRIPTS_PIDFILE"

check "no temporary file is left beside the states" "" "$(leftovers "${WATCHDOGSTAMP%/*}")"

# page_line <next try, epoch>: the settings page's own line for a pool backing off with that next try, its hour over; a time as
# @epoch. The functions write where the shipped age_mover does, and the page reads its own paths
# shellcheck disable=SC2016,SC2028 # php expands its own variables and \n
page_line() {
    watchdog_set "$WATCHDOGSTAMP.cache" "$1" 28800 yes 90 97 "$(bytes 970)" $WD_SIZE
    hour_passed cache
    {
        echo '<?php if (function_exists("_") === false) { function _($s) { return $s; } } function my_time($t) { return "@$t"; }
            function my_scale($v, &$unit) { $unit = "B"; return $v; } $cfg = ["watchdog" => "yes"];'
        sed -n '/^\$watchdogBackoff = \[\];$/,/^\$om = /{/^\$om = /!p}' "$PLUGIN/Mover.tuning.page"
        echo 'echo implode("\n", $watchdogBackoff);'
    } >"$T/page.php"
    "$PHP" "$T/page.php" 2>&1
}
watchdog_case "the settings page's next try for a pool that backs off, with and without a stop"
eval "$(grep '^WATCHDOG[A-Z]*=' "$PLUGIN/cfg.sh")"
rm -f "$WATCHDOGSTAMP".* "$WATCHDOGFROM"
now=$(date +%s)
line='Backing off: cache still 97% after last run. Next try'
check "no stop" "$line @$((now + 9000)), or sooner once it holds 30000000000 B more." "$(page_line $((now + 9000)))"
watchdog_hold
held=$(stat -c %Y "$WATCHDOGFROM")
check "a stop: the early try waits for the hour" "$line @$((now + 9000)), or from @$held once it holds 30000000000 B more." \
    "$(page_line $((now + 9000)))"
check "a stop, and the next try within the hour: it waits too" "$line @$held." "$(page_line $((now + 60)))"
rm -f "$WATCHDOGSTAMP".* "$WATCHDOGFROM" "$T/page.php"

# run.sh keeps $T for the next test file: the share loop there would take these shares
rm -f "$MOVER_PHP" "$T/bin/logger" /var/local/emhttp/var.ini "$T/shares"/*.cfg
finish
