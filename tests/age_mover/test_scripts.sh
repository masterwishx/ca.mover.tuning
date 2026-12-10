#!/bin/bash
# shellcheck disable=SC1091,SC2034 # lib.sh is sourced from this folder and reads CASE
# The before and after scripts of a Mover Tuning run: the real age_mover start on share sh, with Unraid's config files as
# lib.sh's share writes them. Then with_scripts' hold on the moves between its steps, the real share_mover as its move.
. "$(dirname "$0")/lib.sh"
unraid_paths
WS=$PLUGIN/with_scripts
SM=$PLUGIN/share_mover
PIDF=/var/run/mover.pid
HOLD=/var/run/mover.with_scripts.pid
SOFT=$(sed -n 's/^SOFTSTOPFILE="\(.*\)"$/\1/p' "$AM")
[ -n "$SOFT" ] || { echo "test_scripts.sh: no SOFTSTOPFILE read from $AM" >&2; exit 2; }
cat >"$T/bin/logger" <<EOF
#!/bin/bash
printf '%s\n' "\${@: -1}" >>"$T/syslog"
EOF
chmod 755 "$T/bin/logger"
echo 'version="7.2.0"' >/etc/unraid-version
mkdir -p "$T/scripts"
BEFORE=$T/scripts/before AFTER=$T/scripts/after RAN=$T/scripts/ran
export MOVER_RUN_METHOD=cron MT_BEFORE_SCRIPT=$BEFORE MT_AFTER_SCRIPT=$AFTER

# script <before|after> [line]...: the script notes its name and the pid the pid file holds, then runs the lines
script() {
    # shellcheck disable=SC2016 # the script expands its own $(cat)
    { printf '#!/bin/bash\necho "%s $(cat %q 2>/dev/null)" >>%q\n' "$1" "$PIDF" "$RAN"; printf '%s\n' "${@:2}"; } >"$T/scripts/$1"
    chmod 755 "$T/scripts/$1"
}
# cleared <case> [key value]...: share sh, cache:yes and moved whatever its pool's use, a.txt and b.txt on its pool, and
# both scripts; no syslog line, script note, log, soft stop or stop output
cleared() {
    share "$@" movingThreshold 0 freeingThreshold 0 loggingFolder "$T/logs"
    rm -rf "$T/syslog" "$RAN" "$T/logs" "$T/bin/rsync" "$SOFT" "$NOTIFY_LOG" "$T/stop.out" "$T/start.out" "$T/start.rc"
    hash -r
    script before
    script after
    mk cache sh/a.txt sh/b.txt
}
# scripts_case <case> [key value]...: cleared, with the scripts in Mover Tuning's settings
scripts_case() { cleared "$1" yes beforeScript "$BEFORE" afterScript "$AFTER" "${@:2}"; }
# emptying: Unraid empties disk1, which holds share sh's e.txt
emptying() { echo 'shareUserEmptying="disk1"' >>/boot/config/share.cfg && mk disk1 sh/e.txt; }
# start_run: the real age_mover start in the background; RUN is its pid
start_run() {
    (cd "$T/cwd" && exec bash "$AM" start) >"$T/out" 2>"$T/err" &
    RUN=$!
}
# ended <exit status> [line]: once the run ends, its exit status, and nothing on stderr but that line, which bash
# prints for a script a stop ends only as it reaps it in time; its output is the log
ended() {
    wait "$RUN" 2>/dev/null
    check "the run exited $1" "$1" "$?"
    check "the run's stderr held nothing${2:+ but $2}" "" "$(if [ -n "${2:-}" ]; then grep -vxF -- "$2" "$T/err"; else cat "$T/err"; fi)"
    cp "$T/out" "$MOVER_LOG"
}
# noted <before|after>: until that script notes it ran, at most 10 s
noted() { for _ in $(seq 100); do grep -qs "^$1 " "$RAN" && return; sleep 0.1; done; }
# stopped: until the plugin's stop ends, at most 10 s
stopped() { for _ in $(seq 100); do grep -qs 'mover: stopped' "$T/stop.out" && return; sleep 0.1; done; }
ran() { check "the scripts that ran, and the pid each found: ${*:-none}" "$( (($#)) && printf '%s\n' "$@")" "$(cat "$RAN" 2>/dev/null)"; }
one_left() { check "one file is still on the pool" 1 "$(find /mnt/cache/sh -type f | wc -l)"; }

scripts_case 'a soft stop during the moves: the after script still runs while the pid file names the run, and no disk is emptied'
emptying
after_first_rsync "touch $SOFT"
start_run
ended 0
ran "before $RUN" "after $RUN"
log_has 'Soft Stopping requested'
log_has "Launching after script: $AFTER"
one_left
holds disk1 sh sh/e.txt
gone "$PIDF"

scripts_case 'a run with a disk being emptied: its share folders move off it, and both scripts run'
emptying
start_run
ended 0
ran "before $RUN" "after $RUN"
holds disk1
cache_is sh sh/e.txt

# find is the stand-in's hook: it asks the soft stop as the first share folder moves off the disk
scripts_case 'a soft stop asked while a disk is emptied: the next share folder stays on it, and the after script runs'
emptying
printf '%s\n' 'shareUseCache="no"' >/boot/config/shares/sh2.cfg
mk disk1 sh2/f.txt
cat >"$T/bin/find" <<EOF
#!/bin/bash
[ "\$1" != /mnt/disk1/sh ] || [ -e $(printf %q "$SOFT") ] || touch $(printf %q "$SOFT")
exec /usr/bin/find "\$@"
EOF
chmod 755 "$T/bin/find"
hash -r
start_run
ended 0
ran "before $RUN" "after $RUN"
holds disk1 sh2 sh2/f.txt
rm -f "$T/bin/find"
hash -r

scripts_case 'Test Mode with a disk being emptied: nothing moves off it, the log says what would, and both scripts run' testmode yes
emptying
start_run
ended 0
ran "before $RUN" "after $RUN"
holds disk1 sh sh/e.txt
log_has 'TEST MODE: Would move the share folders off the disks being emptied: disk1'

scripts_case "the plugin's stop during the moves: the after script runs before the pid file goes, and the stop waits for it"
script after 'sleep 3'
after_first_rsync "( setsid bash $(printf %q "$AM") stop </dev/null >$T/stop.out 2>&1 & ); sleep 10"
start_run
ended 143
stopped
ran "before $RUN" "after $RUN"
check "the stop waited for the run" "$(printf '%s\n' 'mover: waiting for the run to end' 'mover: stopped')" "$(cat "$T/stop.out" 2>&1)"
log_has "Launching after script: $AFTER"
one_left
gone "$PIDF"

scripts_case "the plugin's stop during the before script: the after script runs, and nothing moves"
script before 'sleep 30'
start_run
noted before
bash "$AM" stop >"$T/stop.out" 2>&1
ended 143 Terminated
ran "before $RUN" "after $RUN"
log_has 'Before script finished with result: 143'
log_has "Launching after script: $AFTER"
cache_is sh sh/a.txt sh/b.txt
gone "$PIDF"

# the run alone, as Unraid's own stop signals it: the run ends the before script, then the after script starts from its
# EXIT trap, which ignores a stop
scripts_case 'a stop of the run alone during the before script ends it before the after script starts; the plugin stop then ends the hung after script, and the pid file goes'
# the before script takes 2 s to end on a TERM, which a second TERM cuts short, and ends with 5
script before 'trap "sleep 2; exit 5" TERM' 'while :; do sleep 0.1; done'
# its pid before the note the case waits for
sed -i "1a echo \$\$ >$(printf %q "$T/before.pid")" "$BEFORE"
script after "! kill -0 \"\$(cat $(printf %q "$T/before.pid"))\" 2>/dev/null || echo 'the before script still ran' >>$(printf %q "$RAN")" \
    'sleep 30' "echo 'after the sleep' >>$(printf %q "$RAN")"
start_run
noted before
kill -TERM "$RUN"
sleep 0.5
kill -TERM "$RUN"
noted after
bash "$AM" stop >"$T/stop.out" 2>&1
ended 143 Terminated
ran "before $RUN" "after $RUN"
log_has 'Before script finished with result: 5'
log_has 'After script finished with result: 143'
check "the plugin's stop ended" 'mover: stopped' "$(tail -n 1 "$T/stop.out" 2>&1)"
gone "$PIDF"

scripts_case "a stop of the run alone during the before script's command: the stop ends the command too"
script before "bash -c 'sleep 3; echo \"before work ended\" >>$(printf %q "$RAN")'"
start_run
noted before
kill -TERM "$RUN"
ended 143 Terminated
# past the command's 3 s
sleep 4
ran "before $RUN" "after $RUN"
gone "$PIDF"

scripts_case "the plugin's stop during the before script, whose worker cleans up for 3 s on a TERM after the script has ended: the after script starts once the worker has ended"
script before "worker() { trap 'sleep 3; echo \"worker ended\" >>$(printf %q "$RAN"); exit' TERM; while :; do sleep 0.1; done; }" \
    'worker & wait'
start_run
noted before
bash "$AM" stop >"$T/stop.out" 2>&1
ended 143 Terminated
# the worker's line, in this case's notes whenever it ends
noted worker
ran "before $RUN" "worker ended" "after $RUN"
log_lacks 'still run after a minute'
gone "$PIDF"

scripts_case "a stop of the run alone during the before script, whose worker ignores a TERM: a minute on, the run says so, runs the after script and ends"
script before "bash -c 'echo \$\$ >$(printf %q "$T/worker.pid"); trap \"\" TERM; while :; do sleep 0.1; done' & wait"
# the run's minute of 1 s waits passes at once
printf '#!/bin/bash\n[ "$*" = 1 ] || exec /bin/sleep "$@"\n' >"$T/bin/sleep"
chmod 755 "$T/bin/sleep"
hash -r
start_run
noted before
kill -TERM "$RUN"
ended 143 Terminated
ran "before $RUN" "after $RUN"
log_has 'Processes the before script started still run after a minute; the run ends without waiting for them'
kill -KILL "$(cat "$T/worker.pid")"
rm -f "$T/bin/sleep"
hash -r

scripts_case "the plugin's stop during the after script at the end of the run: the stop ends it, and it does not run again"
script after 'sleep 30'
start_run
noted after
bash "$AM" stop >"$T/stop.out" 2>&1
ended 143 Terminated
ran "before $RUN" "after $RUN"
log_count 1 "Launching after script: $AFTER"
gone "$PIDF"

# after the settings are read: the scripts' too
scripts_case 'a run that cannot start (one pool, /mnt/user0 not mounted): neither script runs'
rm /boot/config/pools/fast.cfg
start_run
ended 5
log_has 'Fatal error: cache not present, or only cache present, and less than 2 pools set up.'
ran
gone "$PIDF"

# with_scripts <exit status>: with_scripts with the per-share Move of sh, as mover.php starts it, its scripts from the
# environment; its output is the log
with_scripts() {
    (cd "$T/cwd" && bash "$WS" bash "$SM" sh) >"$T/out" 2>"$T/err"
    check "with_scripts exited $1" "$1" "$?"
    check "with_scripts wrote nothing on stderr" "" "$(cat "$T/err")"
    cp "$T/out" "$MOVER_LOG"
}
STARTS="$(printf %q "$AM") start >$(printf %q "$T/start.out") 2>&1; echo \$? >$(printf %q "$T/start.rc")"
SCRIPTS_LOG=("Launching before script: $BEFORE" 'Before script finished with result: OK' "Launching after script: $AFTER"
    'After script finished with result: OK')
started_refused() {
    check 'the Mover Tuning run it started exited 1' 1 "$(cat "$T/start.rc" 2>&1)"
    check 'and said so' 'mover: already running' "$(cat "$T/start.out" 2>&1)"
}

cleared 'with_scripts: a Mover Tuning run started during its before script does not start, and its per-share Move runs' yes
script before "$STARTS"
with_scripts 0
started_refused
ran 'before ' 'after '
array_is sh sh/a.txt sh/b.txt
syslog_is "${SCRIPTS_LOG[@]}"
gone "$HOLD"

cleared 'with_scripts: a Mover Tuning run started during its after script does not start' yes
script after "$STARTS"
with_scripts 0
started_refused
array_is sh sh/a.txt sh/b.txt
gone "$HOLD"

cleared 'with_scripts while another with_scripts holds the moves: nothing runs, and the syslog says why' yes
bg with_scripts sleep 30
echo $! >"$HOLD"
with_scripts 1
ran
cache_is sh sh/a.txt sh/b.txt
syslog_is 'Mover Tuning: the move did not start: another move is running'
check 'the hold still names the other with_scripts' "$!" "$(cat "$HOLD" 2>&1)"
kill $!
wait $! 2>/dev/null

cleared 'with_scripts, a move that exits 3: the syslog says so, and the after script still runs' yes
(cd "$T/cwd" && bash "$WS" bash -c 'exit 3') >"$T/out" 2>"$T/err"
check 'with_scripts exited 3' 3 "$?"
ran 'before ' 'after '
syslog_is "${SCRIPTS_LOG[@]:0:2}" 'The move exited 3' "${SCRIPTS_LOG[@]:2}"
gone "$HOLD"

rm -rf "${ROOTS[@]}" /boot/config /var/local/emhttp /usr/local/emhttp/state /etc/unraid-version "$PIDF" "$PIDF.lock" "$HOLD" "$SOFT" "$T/scripts" \
    "$T/bin/logger" "$T/bin/rsync" "$T/logs" "$T/stop.out" "$T/start.out" "$T/start.rc" "$T/before.pid"
finish
