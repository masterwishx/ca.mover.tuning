#!/bin/bash
# shellcheck disable=SC1091,SC2034 # lib.sh is sourced from this folder and reads CASE
# The before and after scripts of a Mover Tuning run: the real age_mover start on share sh, with Unraid's config files as
# lib.sh's share writes them. Then with_scripts (the real share_mover as its move): its hold, and stop, softstop, status;
# then mover.php's reads of the hold, and moverProgress.php's of the soft stop.
. "$(dirname "$0")/lib.sh"
unraid_paths
WS=$PLUGIN/with_scripts
SM=$PLUGIN/share_mover
PIDF=/var/run/mover.pid
HOLD=/var/run/mover.with_scripts.pid
SOFT=$(sed -n 's/^SOFTSTOPFILE="\(.*\)"$/\1/p' "$PLUGIN/cfg.sh")
[ -n "$SOFT" ] || { echo "test_scripts.sh: no SOFTSTOPFILE read from $PLUGIN/cfg.sh" >&2; exit 2; }
WDFROM=$(sed -n 's/^WATCHDOGFROM="\(.*\)"$/\1/p' "$PLUGIN/cfg.sh")
[ -n "$WDFROM" ] || { echo "test_scripts.sh: no WATCHDOGFROM read from $PLUGIN/cfg.sh" >&2; exit 2; }
# plain_logger: a logger that notes each message in $T/syslog
plain_logger() {
    cat >"$T/bin/logger" <<EOF
#!/bin/bash
printf '%s\n' "\${@: -1}" >>"$T/syslog"
EOF
    chmod 755 "$T/bin/logger"
}
plain_logger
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
# both scripts; no syslog line, script note, log, soft stop, hold of the cache watchdog or stop output
cleared() {
    share "$@" movingThreshold 0 freeingThreshold 0 loggingFolder "$T/logs"
    rm -rf "$T/syslog" "$RAN" "$T/logs" "$T/bin/rsync" "$SOFT" "$WDFROM" "$NOTIFY_LOG" "$T/stop.out" "$T/start.out" "$T/start.rc"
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
# waiting: until the plugin's stop says that it waits for the run, at most 10 s
waiting() { for _ in $(seq 100); do grep -qs 'mover: waiting' "$T/stop.out" && return; sleep 0.1; done; }
# over: until the run ends; one still there after 20 s is killed, so a run left held fails its case and does not hang the test
over() {
    for _ in $(seq 200); do kill -0 "$RUN" 2>/dev/null || return; sleep 0.1; done
    kill -KILL "$RUN"
}
# busy_stopper: until unset -f kill, what is started from here waits 0.3 s after each TERM it sends, as on a busy machine
busy_stopper() {
    # shellcheck disable=SC2329 # killtree calls it
    kill() {
        local p rc=1
        [ "$1" = -TERM ] || { builtin kill "$@"; return; }
        for p in "${@:2}"; do
            ! builtin kill -TERM "$p" || rc=0
            sleep 0.3
        done
        return "$rc"
    }
    export -f kill
}
# no_copy_left: rsync's stand-in runs no more; one that does is killed, so it cannot reach the next case's folders
no_copy_left() {
    check 'no copy goes on after the stop' "" "$(pgrep -f "$T/bin/rsync")"
    pkill -KILL -f "$T/bin/rsync"
}
ran() { check "the scripts that ran, and the pid each found: ${*:-none}" "$( (($#)) && printf '%s\n' "$@")" "$(cat "$RAN" 2>/dev/null)"; }
one_left() { check "one file is still on the pool" 1 "$(find /mnt/cache/sh -type f | wc -l)"; }
on_disk1() { check "files left on the disk being emptied: $1" "$1" "$(find /mnt/disk1 -type f | wc -l)"; }
one_inode() { check "$1 files on the pool are one file of $1 links" "$1 1" "$(find /mnt/cache/sh -type f -links "$1" -printf '%i\n' | awk '{ n++; if (!s[$1]++) f++ } END { print n + 0, f + 0 }')"; }
run_once() { check "Move misplaced files, set to Run once, is $1 after the run" "$1" "$(cfg_read "$CFG" rebalanceShares)"; }
# held <yes|no>: whether the cache watchdog starts no run for an hour, counted from less than a minute ago
held() {
    local left=$(($(stat -c %Y "$WDFROM" 2>/dev/null || echo 0) - $(date +%s)))
    check "the cache watchdog is held for an hour: $1" "$1" "$( ((left > 3540 && left <= 3600)) && echo yes || echo no)"
}

scripts_case 'a soft stop during the moves: the after script still runs while the pid file names the run, no disk is emptied, and Run once stays' \
    rebalanceShares run-once
emptying
after_first_rsync "touch $SOFT"
start_run
ended 0
ran "before $RUN" "after $RUN"
log_has 'Soft Stopping requested'
log_has "Launching after script: $AFTER"
one_left
holds disk1 sh sh/e.txt
run_once run-once
held yes
gone "$PIDF"

scripts_case 'a run with a disk being emptied: its share folders move off it, the names of a hardlinked file as links, and both scripts run' \
    rebalanceShares run-once
emptying
mk disk1 sh/a/1.txt sh/b/2.txt
ln /mnt/disk1/sh/a/1.txt /mnt/disk1/sh/z.txt
ln /mnt/disk1/sh/a/1.txt "/mnt/disk1/sh/b/a [b] \$x.txt"
# as cp -al leaves a symlink to a folder
ln -s a /mnt/disk1/sh/l1
ln -P /mnt/disk1/sh/l1 /mnt/disk1/sh/b/l2
start_run
ended 0
ran "before $RUN" "after $RUN"
holds disk1
cache_is sh sh/a sh/a/1.txt sh/b sh/b/2.txt "sh/b/a [b] \$x.txt" sh/b/l2 sh/e.txt sh/l1 sh/z.txt
one_inode 3
check 'the symlinks on the pool are one inode' 1 "$(find /mnt/cache/sh -type l -links 2 -printf '%i\n' | sort -u | wc -l)"
run_once no
held no

scripts_case 'a soft stop asked while a disk is emptied: the file in hand moves, the rest stays, the after script runs, and Run once is used up' \
    rebalanceShares run-once
emptying
printf '%s\n' 'shareUseCache="no"' >/boot/config/shares/sh2.cfg
mk disk1 sh/f.txt sh/g.txt sh/d/h.txt sh2/i.txt
move_hook "touch $(printf %q "$SOFT")"
start_run
ended 0
move_unhook
ran "before $RUN" "after $RUN"
on_disk1 4
log_count 1 'Soft Stopping requested'
log_lacks 'Not moved'
run_once no
held yes

scripts_case 'a stop of the run alone while a disk is emptied: nothing moves after the file in hand, and the after script runs once that has moved'
emptying
mk disk1 sh/f.txt sh/g.txt sh/d/h.txt
move_hook "kill -TERM \"\$(cat $PIDF)\"; sleep 1; echo 'a file moved' >>$(printf %q "$RAN")"
start_run
ended 143
move_unhook
ran "before $RUN" 'a file moved' "after $RUN"
on_disk1 3
held yes

# the walk in reverse order of names, so the first file handed over is z.txt, with its link y.txt
scripts_case 'files linked and unlinked while a disk is emptied: each file moves with the names it has by then'
emptying
mk disk1 sh/z.txt sh/c1.txt sh/b1.txt
ln /mnt/disk1/sh/z.txt /mnt/disk1/sh/y.txt
ln /mnt/disk1/sh/b1.txt /mnt/disk1/sh/b2.txt
ln /mnt/disk1/sh/b1.txt /mnt/disk1/sh/b3.txt
# shellcheck disable=SC2016 # the stand-in expands its own $@
standin find '[ "$2" != -depth ] || { /usr/bin/find "$@" | sort -r; exit; }'
move_hook "[ ! -e /mnt/disk1/sh/b3.txt ] || { rm /mnt/disk1/sh/b3.txt; ln /mnt/disk1/sh/c1.txt /mnt/disk1/sh/c2.txt; }"
start_run
ended 0
move_unhook
rm -f "$T/bin/find"
hash -r
holds disk1
cache_is sh sh/b1.txt sh/b2.txt sh/c1.txt sh/c2.txt sh/e.txt sh/y.txt sh/z.txt
check 'the pairs are links' '3 pairs' "$(find /mnt/cache/sh -type f -links 2 -printf '%i\n' | sort | uniq -c | awk '$1 == 2 { n++ } END { print n + 0, "pairs" }')"
log_lacks 'No such file'

# the folders get their dates back, by touch, as soon as the moves are done
scripts_case 'a soft stop asked as the folders get their dates back after the moves: Run once is used up, as every move was done' \
    rebalanceShares run-once
mk cache sh/d/c.txt
touch -d 2020-01-01 /mnt/cache/sh/d
standin touch "[[ \" \$* \" != *' -m -h '* ]] || /usr/bin/touch $(printf %q "$SOFT") $(printf %q "$T/dated")"
start_run
ended 0
there "$T/dated"
rm -f "$T/bin/touch" "$T/dated"
hash -r
array_is sh sh/a.txt sh/b.txt sh/d sh/d/c.txt
run_once no
held yes

# cleaning_up <command>: mdcmd runs it, once, as the run puts the write method back, the last step of its clean-up after the moves
cleaning_up() {
    echo 'md_write_method="0"' >/var/local/emhttp/var.ini
    mkdir -p /usr/local/sbin
    rm -f "$T/cleaning.run"
    printf '%s\n' "$1" >"$T/cleaning"
    # shellcheck disable=SC2016 # the stand-in expands its own $*
    printf '#!/bin/bash\n[ "$*" = "set md_write_method 0" ] && mv %q %q 2>/dev/null || exit 0\nexec bash %q 2>/dev/null\n' \
        "$T/cleaning" "$T/cleaning.run" "$T/cleaning.run" >/usr/local/sbin/mdcmd
    chmod 755 /usr/local/sbin/mdcmd
}
scripts_case "the plugin's stop as the run cleans up after its moves: Run once is used up, as every move was done" \
    rebalanceShares run-once enableTurbo yes
# mdcmd ends a second after its TERM, so the run gets its own while mdcmd still runs
cleaning_up "trap 'sleep 1; exit 1' TERM; (setsid bash $(printf %q "$AM") stop </dev/null >$(printf %q "$T/stop.out") 2>&1 &); sleep 10"
start_run
ended 143
stopped
there "$T/cleaning.run"
array_is sh sh/a.txt sh/b.txt
run_once no
held yes
gone "$PIDF"
rm -f /usr/local/sbin/mdcmd "$T/cleaning.run"

scripts_case 'a soft stop asked as the after script runs: Run once is used up, as every move was done' rebalanceShares run-once
script after "touch $(printf %q "$SOFT")"
start_run
ended 0
run_once no
held yes

scripts_case 'Run once is used up by a run with nothing to move' rebalanceShares run-once
rm /mnt/cache/sh/a.txt /mnt/cache/sh/b.txt
start_run
ended 0
run_once no

scripts_case 'Test Mode with a disk being emptied: nothing moves off it, the log says what would, both scripts run, and Run once stays' \
    testmode yes rebalanceShares run-once
emptying
start_run
ended 0
ran "before $RUN" "after $RUN"
holds disk1 sh sh/e.txt
run_once run-once
log_has 'TEST MODE: Would move the share folders off the disks being emptied: disk1'

scripts_case "the plugin's stop during the moves: the after script runs before the pid file goes, the stop waits for it, and Run once stays" \
    rebalanceShares run-once
script after 'sleep 3'
after_first_rsync "( setsid bash $(printf %q "$AM") stop </dev/null >$T/stop.out 2>&1 & ); sleep 10"
start_run
ended 143
stopped
ran "before $RUN" "after $RUN"
check "the stop waited for the run" "$(printf '%s\n' 'mover: waiting for the run to end' 'mover: stopped')" "$(cat "$T/stop.out" 2>&1)"
log_has "Launching after script: $AFTER"
# the stop lands as rsync ends, before the run removes the first file's source: both stay on the pool
cache_is sh sh/a.txt sh/b.txt
check "one file reached the array" 1 "$(find /mnt/user0/sh -type f 2>/dev/null | wc -l)"
run_once run-once
held yes
gone "$PIDF"

# pgrep's stand-in gives the stop its first list only once the next file's copy has started, or after 2 s; the first copy
# waits for that list, and the next would take 10 s
scripts_case "the plugin's stop as the run goes from one file to the next: the next copy does not start, or ends too"
rm -rf "$T/first" "$T/listed" "$T/second"
standin rsync "if mkdir $T/first 2>/dev/null; then for _ in {1..100}; do [ ! -e $T/listed ] || break; sleep 0.1; done; else touch $T/second; sleep 10; fi"
cat >"$T/bin/pgrep" <<EOF
#!/bin/bash
out=\$($(command -v pgrep) "\$@")
rc=\$?
if [[ " \$* " == *' -P '* ]] && mkdir $T/listed 2>/dev/null; then
    for _ in {1..20}; do [ ! -e $T/second ] || break; sleep 0.1; done
fi
[ -z "\$out" ] || echo "\$out"
exit \$rc
EOF
chmod 755 "$T/bin/pgrep"
start_run
for _ in $(seq 100); do [ ! -e "$T/first" ] || break; sleep 0.1; done
bash "$AM" stop >"$T/stop.out" 2>&1
rm -f "$T/bin/pgrep"
hash -r
no_copy_left
over
ended 143
ran "before $RUN" "after $RUN"
cache_is sh sh/a.txt sh/b.txt
gone "$PIDF"

# pgrep's stand-in: a Ctrl-C, then the terminal's end, for every process of the stop as it lists the run's
scripts_case "the plugin's stop, its terminal closed as it signals the run: the run and its copy end all the same"
rm -rf "$T/first"
standin rsync "touch $T/first; sleep 10"
start_run
for _ in $(seq 100); do [ ! -e "$T/first" ] || break; sleep 0.1; done
standin pgrep "[[ \" \$* \" != *' -P '* ]] || { kill -INT 0; kill -HUP 0; }"
{ setsid bash "$AM" stop; } >"$T/stop.out" 2>&1
rm -f "$T/bin/pgrep"
hash -r
over
no_copy_left
ended 143
ran "before $RUN" "after $RUN"
cache_is sh sh/a.txt sh/b.txt
gone "$PIDF"

# the run waits for its before script's processes, the stop among them, as the stop waits for the run: their 1 s waits pass
# at once, and either can give up first
scripts_case "a before script that runs the plugin's stop: the stop ends the run, and not itself"
script before "bash $(printf %q "$AM") stop >$(printf %q "$T/stop.out") 2>&1"
printf '#!/bin/bash\n[ "$*" = 1 ] || exec /bin/sleep "$@"\n' >"$T/bin/sleep"
chmod 755 "$T/bin/sleep"
hash -r
start_run
over
for _ in $(seq 100); do grep -qsE '^mover: (stopped|the run )' "$T/stop.out" && break; sleep 0.1; done
check "the stop went on past its signals" 1 "$(grep -cE '^mover: (stopped|the run )' "$T/stop.out")"
ended 143 Terminated
ran "before $RUN" "after $RUN"
cache_is sh sh/a.txt sh/b.txt
gone "$PIDF"
rm -f "$T/bin/sleep"
hash -r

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
held yes
gone "$PIDF"

scripts_case "the plugin's stop on a busy machine during the before script, whose worker cleans up for 3 s on a TERM after the script has ended: the after script starts once the worker has ended"
script before "worker() { trap 'sleep 3; echo \"worker ended\" >>$(printf %q "$RAN"); exit' TERM; while :; do sleep 0.1; done; }" \
    'worker & wait'
start_run
noted before
busy_stopper
bash "$AM" stop >"$T/stop.out" 2>&1
unset -f kill
ended 143 Terminated
# the worker's line, in this case's notes whenever it ends
noted worker
ran "before $RUN" "worker ended" "after $RUN"
log_lacks 'still run a minute after'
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
log_has 'Processes the before script started still run a minute after it ended; going on without them'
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
unmounted /mnt/user0
start_run
ended 5
log_has 'Fatal error: cache not present, or only cache present, and less than 2 pools set up.'
ran
held no
gone "$PIDF"

# with_scripts <exit status> [line]: with_scripts with the per-share Move of sh, its scripts from the environment; its output
# is the log, and nothing is on its stderr but that line (see ended). DIRECT=1 starts share_mover by its path, as mover.php
# does, so with_scripts leaves the forgetrecord to it
with_scripts() {
    local cmd=(bash "$SM" sh)
    [ -z "${DIRECT-}" ] || cmd=("$SM" sh)
    (cd "$T/cwd" && bash "$WS" "${cmd[@]}") >"$T/out" 2>"$T/err"
    check "with_scripts exited $1" "$1" "$?"
    check "with_scripts wrote nothing on stderr${2:+ but $2}" "" "$(if [ -n "${2:-}" ]; then grep -vxF -- "$2" "$T/err"; else cat "$T/err"; fi)"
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
held no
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

# ws_start <command>...: with_scripts with that move in the background; WS_PID is its pid
ws_start() {
    (cd "$T/cwd" && exec bash "$WS" "$@") >"$T/out" 2>"$T/err" &
    WS_PID=$!
}
# ws_ended <exit status> [line]: once with_scripts ends (at most 30 s, then it is killed), its exit status, and nothing on its
# stderr but that line, which a script's bash prints for its command a stop ends only as it reaps it in time (see ended)
ws_ended() {
    for _ in $(seq 300); do kill -0 "$WS_PID" 2>/dev/null || break; sleep 0.1; done
    kill -KILL "$WS_PID" 2>/dev/null
    wait "$WS_PID" 2>/dev/null
    check "with_scripts exited $1" "$1" "$?"
    # its own bash's line for the step a stop had to KILL
    # shellcheck disable=SC2016 # the text of cfg.sh's command
    [ "$1" != 137 ] || sed -i '/ Killed  *setsid -- "$@"$/d' "$T/err"
    check "with_scripts wrote nothing on stderr${2:+ but $2}" "" "$(if [ -n "${2:-}" ]; then grep -vxF -- "$2" "$T/err"; else cat "$T/err"; fi)"
}
# written <file>: until the file holds something, at most 10 s
written() { for _ in $(seq 100); do [ -s "$1" ] && return; sleep 0.1; done; }
# alive <what> <pid> <yes|no>: whether the process still runs; a zombie has ended (PID 1 here reaps no orphan)
alive() {
    check "$1 $([ "$3" = yes ] && echo still runs || echo has ended)" "$3" \
        "$(ps -o stat= -p "$2" 2>/dev/null | grep -qv '^Z' && echo yes || echo no)"
}
stop_out() { check "the plugin's stop said" "$(printf '%s\n' "$@")" "$(cat "$T/stop.out" 2>&1)"; }
WAITED=('mover: waiting for the run to end' 'mover: stopped')

# as with_scripts' own trap notes a stop that comes just before a step's traps are set
cleared "runStoppable with a stop already noted: no command starts, and the caller's traps come back" yes
(
    . "$PLUGIN/cfg.sh"
    trap 'echo caller' TERM
    STOPPED=TERM
    SECONDS=0
    runStoppable sleep 30
    echo "$STOPPED $STEP_RC $((SECONDS < 10))"
    trap -p HUP INT TERM
) >"$T/out" 2>&1
check 'the stop, the result, within 10 s, then the traps' "$(printf '%s\n' 'TERM 143 1' "trap -- 'echo caller' SIGTERM")" "$(cat "$T/out")"
# TERM ignored from bash's start: a command that started would outlive the stop
rm -f "$T/started"
# shellcheck disable=SC2016 # bash -c expands its own
(trap '' TERM && exec bash -c '. "$1" && STOPPED=TERM && runStoppable touch "$2"; echo "$STEP_RC"' _ "$PLUGIN/cfg.sh" "$T/started") >"$T/out" 2>&1
check 'with TERM ignored, the result' 143 "$(cat "$T/out")"
gone "$T/started"

cleared "with_scripts: the plugin's stop during its before script ends it and its command; no move starts, the after script runs, and the stop waits for it" yes \
    synchronizeCache yes
# its command outlives every wait here unless the stop ends it
script before "sleep 300 & echo \$! >$(printf %q "$T/child.pid"); wait"
script after 'sleep 3'
ws_start bash "$SM" sh
written "$T/child.pid"
bash "$AM" stop >"$T/stop.out" 2>&1
ws_ended 143
stop_out "${WAITED[@]}"
alive "the before script's command" "$(cat "$T/child.pid")" no
ran 'before ' 'after '
cache_is sh sh/a.txt sh/b.txt
syslog_is "Launching before script: $BEFORE" 'Before script finished with result: 143' 'Mover Tuning: the move did not start: it was stopped' \
    "${SCRIPTS_LOG[@]:2}"
held yes
gone "$HOLD"

# the move's stand-in takes the pid file, as Unraid's mover does, notes each TERM it gets, and ends some 2 s after the first
MOVE="exec 2>/dev/null; echo \$\$ >$(printf %q "$PIDF"); echo \$\$ >$(printf %q "$T/move.pid"); t=''"
MOVE+="; trap 'echo TERM >>$(printf %q "$T/terms"); t=\${t:-\$SECONDS}' TERM; for _ in \$(seq 300); do"
MOVE+=" [ -z \"\$t\" ] || [ \$((SECONDS - t)) -lt 2 ] || { rm -f $(printf %q "$PIDF"); exit 143; }; sleep 0.1; done"
cleared "with_scripts: the plugin's stop during the move signals with_scripts alone, which ends it with one TERM; the after script runs, and the stop waits for it" yes
script after 'sleep 3'
rm -f "$T/terms" "$T/move.pid"
ws_start bash -c "$MOVE"
written "$T/move.pid"
# with_scripts paused: a TERM the move gets meanwhile is the stop's own
kill -STOP "$WS_PID"
bash "$AM" stop >"$T/stop.out" 2>&1 &
stopper=$!
waiting
check 'the move got no TERM from the stop' '' "$(cat "$T/terms" 2>/dev/null)"
kill -CONT "$WS_PID"
wait "$stopper"
ws_ended 143
stop_out "${WAITED[@]}"
alive 'the move' "$(cat "$T/move.pid")" no
check 'the move got one TERM' TERM "$(cat "$T/terms" 2>&1)"
ran 'before ' 'after '
syslog_is "${SCRIPTS_LOG[@]:0:2}" 'The move exited 143' "${SCRIPTS_LOG[@]:2}"
gone "$PIDF"
gone "$HOLD"

cleared "the plugin's stop while with_scripts runs its before script and Unraid's own mover runs beside it: both end" yes
script before 'sleep 30'
ws_start bash "$SM" sh
noted before
bg mover sleep 30
OWN=$!
echo "$OWN" >"$PIDF"
bash "$AM" stop >"$T/stop.out" 2>&1
ws_ended 143 Terminated
stop_out 'mover: stopped'
alive "Unraid's own mover" "$OWN" no
cache_is sh sh/a.txt sh/b.txt
gone "$PIDF"
gone "$HOLD"

cleared "with_scripts: the plugin's stop during its after script ends it" yes
script after 'sleep 30'
ws_start bash "$SM" sh
noted after
bash "$AM" stop >"$T/stop.out" 2>&1
ws_ended 143 Terminated
stop_out 'mover: stopped'
array_is sh sh/a.txt sh/b.txt
syslog_is "${SCRIPTS_LOG[@]:0:3}" 'After script finished with result: 143'
gone "$HOLD"

# in_hand: Unraid's move keeps each call's first file until let_go, whatever signal it gets, as shfs ends the file it has in
# hand, and notes that it has moved; $T/in_hand is there from the first
in_hand() {
    rm -f "$T/in_hand" "$T/let_go"
    move_hook "trap '' TERM; echo 1 >$(printf %q "$T/in_hand"); $UNTIL_LET_GO; echo 'a file moved' >>$(printf %q "$RAN")"
}
# turbo_slow: mdcmd puts the write method back only at let_go; turbo_back: it did, once
turbo_slow() {
    rm -f "$T/turbo" "$T/let_go"
    cleaning_up "$UNTIL_LET_GO; echo back >$(printf %q "$T/turbo")"
}
turbo_back() {
    written "$T/turbo"
    check 'the write method went back' back "$(cat "$T/turbo" 2>&1)"
    log_count 1 'Restoring original turbo write mode Read/modify/write'
    rm -f /usr/local/sbin/mdcmd "$T/cleaning.run"
}

scripts_case "Unraid's own stop during a copy by rsync, the write method slow to go back: the run ends by force, but its copy ends, the after script runs after it, the cache watchdog is held, and the write method goes back" \
    enableTurbo yes
turbo_slow
standin rsync "trap 'echo the copy ended >>$(printf %q "$RAN"); exit 20' TERM; echo 1 >$(printf %q "$T/in_hand"); sleep 60 & wait"
rm -f "$T/in_hand"
start_run
written "$T/in_hand"
unraid_stop
let_go
ended 137
noted after
no_copy_left
# the pid file went with the stop
ran "before $RUN" 'the copy ended' 'after '
cache_is sh sh/a.txt sh/b.txt
held yes
turbo_back

scripts_case "the plugin's stop during a copy by rsync that takes a second to end: the after script runs after it, and waits for no other program's rsync"
# as Unraid's File Manager runs its own: in the process group of a run started from the web page, without a parent
mkdir -p "$T/other" && cp "$(command -v sleep)" "$T/other/rsync"
("$T/other/rsync" 60 >/dev/null 2>&1 & echo $! >"$T/other/pid")
standin rsync "trap 'sleep 1; echo the copy ended >>$(printf %q "$RAN"); exit 20' TERM; echo 1 >$(printf %q "$T/in_hand"); sleep 60 & wait"
rm -f "$T/in_hand"
start_run
written "$T/in_hand"
bash "$AM" stop >"$T/stop.out" 2>&1
ended 143
alive "the other program's rsync" "$(cat "$T/other/pid")" yes
kill "$(cat "$T/other/pid")"
ran "before $RUN" 'the copy ended' "after $RUN"
cache_is sh sh/a.txt sh/b.txt
held yes
gone "$PIDF"

scripts_case "Unraid's own stop while Unraid's move has a file in hand that takes longer than the stop waits: the run ends by force, but the after script runs once that has moved" \
    movefilesTool move
in_hand
start_run
written "$T/in_hand"
unraid_stop
let_go
ended 137
noted after
move_unhook
ran "before $RUN" 'a file moved' 'after '
one_left
held yes

# the stopped run's file stays in hand until the other's before script has started, which takes 2 s more; between
# with_scripts' steps no pid file names a mover
for other in "Mover Tuning run" with_scripts; do
    scripts_case "Unraid's own stop while Unraid's move has a file in hand, and a $other starts before that has moved: the stopped run's after script runs once the other has ended" \
        movefilesTool move
    rm -f "$T/in_hand" "$T/other_runs"
    script before "[ ! -e '$T/in_hand' ] || { echo 1 >'$T/other_runs'; sleep 2; }"
    move_hook "echo 1 >'$T/in_hand'; for _ in {1..600}; do [ ! -e '$T/other_runs' ] || break; sleep 0.1; done"
    start_run
    written "$T/in_hand"
    stopped_run=$RUN
    unraid_stop
    ended 137
    if [ "$other" = with_scripts ]; then
        ws_start bash -c "echo 'the other moves' >>$(printf %q "$RAN")"
        ws_ended 0
        other_ran=('before ' 'the other moves' 'after ')
    else
        start_run
        ended 0
        other_ran=("before $RUN" "after $RUN")
    fi
    for _ in $(seq 100); do [ "$(grep -c '^after' "$RAN")" -lt 2 ] || break; sleep 0.1; done
    move_unhook
    ran "before $stopped_run" "${other_ran[@]}" 'after '
done

scripts_case "the plugin's stop while Unraid's move has a file in hand: the after script runs once that has moved, and the stop waits for it" movefilesTool move
in_hand
start_run
written "$T/in_hand"
bash "$AM" stop >"$T/stop.out" 2>&1 &
stopper=$!
waiting
let_go
wait "$stopper"
ended 143
move_unhook
ran "before $RUN" 'a file moved' "after $RUN"
stop_out "${WAITED[@]}"
one_left
held yes
gone "$PIDF"

# without an after script too: the run ends, and frees its pid file, only once its file in hand has moved
cleared "the plugin's stop while Unraid's move has a file in hand, no after script set: the run and the stop wait until that has moved" yes movefilesTool move
in_hand
start_run
written "$T/in_hand"
bash "$AM" stop >"$T/stop.out" 2>&1 &
stopper=$!
waiting
check "the pid file still names the run" "$RUN" "$(cat "$PIDF" 2>&1)"
let_go
wait "$stopper"
ended 143
move_unhook
ran 'a file moved'
stop_out "${WAITED[@]}"
one_left
held yes
gone "$PIDF"

cleared "Unraid's own stop while Unraid's move has a file in hand, no after script set: the run ends by force, and nothing of it is left once that has moved" yes \
    movefilesTool move
in_hand
start_run
written "$T/in_hand"
unraid_stop
let_go
ended 137
for _ in $(seq 100); do pgrep -f "$AM start" >/dev/null || break; sleep 0.1; done
check "the run's processes still there" "" "$(pgrep -af "$AM start")"
move_unhook
ran 'a file moved'
one_left
held yes

cleared "with_scripts: Unraid's own stop during the per-share Move, the write method slow to go back: nothing moves after the file in hand, the after script runs once that has moved, the cache watchdog is held, and the write method goes back" yes \
    enableTurbo yes
turbo_slow
in_hand
ws_start "$SM" sh
written "$T/in_hand"
unraid_stop
let_go
ws_ended 137
cp "$T/out" "$MOVER_LOG"
move_unhook
ran 'before ' 'a file moved' 'after '
one_left
syslog_is "${SCRIPTS_LOG[@]:0:2}" 'The move exited 137' "${SCRIPTS_LOG[@]:2}"
held yes
turbo_back
gone "$HOLD"

# as Unraid 7.4's mover, which bash ends only once the move in hand has
cleared "with_scripts: Unraid's own stop during Unraid's mover, whose file in hand takes longer than the stop waits: the after script runs once it has moved, and the cache watchdog is held" yes
rm -f "$T/in_hand" "$T/let_go"
ws_start bash -c "echo \$\$ >$PIDF; trap 'exit 143' TERM; (trap '' TERM; echo 1 >$(printf %q "$T/in_hand"); $UNTIL_LET_GO; echo 'a file moved' >>$(printf %q "$RAN")); :"
written "$T/in_hand"
unraid_stop
let_go
ws_ended 137
ran 'before ' 'a file moved' 'after '
syslog_is "${SCRIPTS_LOG[@]:0:2}" 'The move exited 137' "${SCRIPTS_LOG[@]:2}"
held yes
gone "$HOLD"

# the 1 s waits of with_scripts and of the stop pass at once
cleared "with_scripts: the plugin's stop during the per-share Move, whose file in hand takes longer than a minute: nothing moves after it, and the after script runs once it has moved" yes
printf '#!/bin/bash\n[ "$*" = 1 ] || exec /bin/sleep "$@"\n' >"$T/bin/sleep"
chmod 755 "$T/bin/sleep"
hash -r
in_hand
ws_start "$SM" sh
written "$T/in_hand"
bash "$AM" stop >"$T/stop.out" 2>&1
stop_out "${WAITED[0]}" \
    "mover: the run (pid $WS_PID) has not ended after a minute; it may wait for the file in hand to move, and if its after script is running, a second stop ends it"
let_go
ws_ended 143 Terminated
move_unhook
rm -f "$T/bin/sleep"
hash -r
ran 'before ' 'a file moved' 'after '
one_left
syslog_is "${SCRIPTS_LOG[@]:0:2}" 'The move exited 143' "${SCRIPTS_LOG[@]:2}"
gone "$HOLD"

cleared "with_scripts: a soft stop during its before script lets it finish; no move starts, the after script runs, and the soft stop goes" yes \
    synchronizeCache yes
script before "for _ in \$(seq 100); do [ -e $(printf %q "$SOFT") ] && break; sleep 0.1; done"
ws_start bash "$SM" sh
noted before
bash "$AM" softstop >"$T/stop.out" 2>&1
ws_ended 1
stop_out 'Soft Stop Requested'
ran 'before ' 'after '
cache_is sh sh/a.txt sh/b.txt
syslog_is "${SCRIPTS_LOG[@]:0:2}" 'Mover Tuning: the move did not start: a soft stop was asked' "${SCRIPTS_LOG[@]:2}"
held yes
gone "$SOFT"
gone "$HOLD"

cleared "with_scripts: a soft stop as the move starts, before it takes the pid file: the move runs, and the syslog says so" yes
(cd "$T/cwd" && bash "$WS" bash -c "bash $(printf %q "$AM") softstop >$(printf %q "$T/stop.out") 2>&1; echo \$\$ >$(printf %q "$PIDF"); rm $(printf %q "$PIDF")") \
    >"$T/out" 2>"$T/err"
check 'with_scripts exited 0' 0 "$?"
stop_out 'Soft Stop Requested'
ran 'before ' 'after '
syslog_is "${SCRIPTS_LOG[@]:0:2}" 'Mover Tuning: the soft stop came once the move had started, which cannot be soft stopped' \
    "${SCRIPTS_LOG[@]:2}"
gone "$SOFT"
gone "$HOLD"

# the logger's hook: the plugin's stop as with_scripts logs the before script's end, which it waits for
cat >"$T/bin/logger" <<EOF
#!/bin/bash
printf '%s\n' "\${@: -1}" >>"$T/syslog"
[ "\${*: -1}" != 'Before script finished with result: OK' ] || { (setsid bash $(printf %q "$AM") stop >$(printf %q "$T/stop.out") 2>&1 &); sleep 3; }
EOF
cleared "with_scripts: the plugin's stop between its steps: no move starts, the after script runs, and the stop waits for it" yes
with_scripts 143
stopped
stop_out "${WAITED[@]}"
ran 'before ' 'after '
cache_is sh sh/a.txt sh/b.txt
syslog_is "${SCRIPTS_LOG[@]:0:2}" 'Mover Tuning: the move did not start: it was stopped' "${SCRIPTS_LOG[@]:2}"
gone "$HOLD"

# the logger's hook: the plugin's stop as with_scripts logs the move's result, before the after script's turn
sed -i 's/Before script finished with result: OK/The move exited 3/' "$T/bin/logger"
cleared "with_scripts: the plugin's stop after the move, before the after script: the after script runs to its end" yes
script after 'sleep 1'
(cd "$T/cwd" && bash "$WS" bash -c 'exit 3') >"$T/out" 2>"$T/err"
check 'with_scripts exited 143' 143 "$?"
stopped
stop_out "${WAITED[@]}"
ran 'before ' 'after '
syslog_is "${SCRIPTS_LOG[@]:0:2}" 'The move exited 3' "${SCRIPTS_LOG[@]:2}"
gone "$HOLD"

# the logger's hook: the plugin's stop as with_scripts logs the before script's launch
sed -i "s|The move exited 3|${SCRIPTS_LOG[0]}|" "$T/bin/logger"
cleared "with_scripts: the plugin's stop as the before script is launched: it does not start, no move starts, and the after script runs" yes
with_scripts 143
stopped
stop_out "${WAITED[@]}"
ran 'after '
syslog_is "${SCRIPTS_LOG[0]}" 'Before script did not start: it was stopped' 'Mover Tuning: the move did not start: it was stopped' \
    "${SCRIPTS_LOG[@]:2}"
gone "$HOLD"

# the logger's hook: the plugin's stop as with_scripts logs the after script's launch, which it then runs to its end
sed -i "s|${SCRIPTS_LOG[0]}|${SCRIPTS_LOG[2]}|" "$T/bin/logger"
cleared "with_scripts: the plugin's stop as the after script is launched: it runs to its end" yes
script after 'sleep 1'
with_scripts 143
stopped
stop_out "${WAITED[@]}"
ran 'before ' 'after '
syslog_is "${SCRIPTS_LOG[@]}"
gone "$HOLD"
plain_logger

# dirname is the stand-in's hook: its first call once $T/hook is there runs it, and age_mover calls it as it loads;
# $T/hook.forget waits for an age_mover forgetrecord (share_mover's own, in the move's step)
cat >"$T/bin/dirname" <<EOF
#!/bin/bash
[ ! -e $(printf %q "$T/hook") ] || { mv -f $(printf %q "$T/hook") $(printf %q "$T/hook.run") && bash $(printf %q "$T/hook.run"); }
[ ! -e $(printf %q "$T/hook.forget") ] || ! ps -o args= -p "\$PPID" | grep -q ' forgetrecord$' ||
    { mv -f $(printf %q "$T/hook.forget") $(printf %q "$T/hook.run") && bash $(printf %q "$T/hook.run"); }
exec $(printf %q "$(PATH=${PATH#"$T/bin:"} command -v dirname)") "\$@"
EOF
chmod 755 "$T/bin/dirname"
hash -r
cleared "with_scripts: the plugin's stop on a busy machine as share_mover's own forgetrecord loads: the move ends, nothing moves, and the after script runs" yes
printf '(setsid bash %q stop >%q 2>&1 &); sleep 3\n' "$AM" "$T/stop.out" >"$T/hook.forget"
busy_stopper
DIRECT=1 with_scripts 143 Terminated
unset -f kill
stopped
check "the plugin's stop ended" 'mover: stopped' "$(tail -n 1 "$T/stop.out" 2>&1)"
ran 'before ' 'after '
cache_is sh sh/a.txt sh/b.txt
syslog_is "${SCRIPTS_LOG[@]:0:2}" 'The move exited 143' "${SCRIPTS_LOG[@]:2}"
gone "$HOLD"

cleared "with_scripts: a soft stop as share_mover's own forgetrecord loads: no move starts, and the after script runs" yes
printf 'bash %q softstop >%q 2>&1\n' "$AM" "$T/stop.out" >"$T/hook.forget"
DIRECT=1 with_scripts 1
stop_out 'Soft Stop Requested'
held yes
ran 'before ' 'after '
cache_is sh sh/a.txt sh/b.txt
syslog_is "${SCRIPTS_LOG[@]:0:2}" 'Mover Tuning: the move did not start: a soft stop was asked for' 'The move exited 1' "${SCRIPTS_LOG[@]:2}"
gone "$SOFT"
gone "$HOLD"

# the hook's grandparent, past dirname's stand-in, is the forgetrecord
# shellcheck disable=SC2016 # the hook expands its own $PPID
forget_stop='kill -TERM "$(ps -o ppid= -p "$PPID")"; sleep 0.5'
cleared "with_scripts: Unraid's own stop of share_mover's forgetrecord: nothing moves, the after script runs, and the cache watchdog is held" yes
printf '%s\n' "$forget_stop" >"$T/hook.forget"
DIRECT=1 with_scripts 143 Terminated
ran 'before ' 'after '
cache_is sh sh/a.txt sh/b.txt
syslog_is "${SCRIPTS_LOG[@]:0:2}" 'The move exited 143' "${SCRIPTS_LOG[@]:2}"
held yes
gone "$HOLD"

cleared "with_scripts: Unraid's own stop of its forgetrecord before Unraid's mover: no move starts, the after script runs, and the cache watchdog is held" yes
printf '%s\n' "$forget_stop" >"$T/hook.forget"
with_scripts 143
ran 'before ' 'after '
cache_is sh sh/a.txt sh/b.txt
syslog_is "${SCRIPTS_LOG[@]}"
held yes
gone "$HOLD"

# the before script arms the hook, which age_mover movesynced then runs as it loads
soft_hook() { printf 'touch %q\n' "$SOFT" >"$T/hook.cmd" && script before "mv $(printf %q "$T/hook.cmd") $(printf %q "$T/hook")"; }
cleared "with_scripts: a soft stop as its run for the shares that synchronize starts, with none synchronizing: no move starts, and the after script runs" yes
soft_hook
with_scripts 1
ran 'before ' 'after '
cache_is sh sh/a.txt sh/b.txt
syslog_is "${SCRIPTS_LOG[@]:0:2}" 'Mover Tuning: the move did not start: a soft stop was asked' "${SCRIPTS_LOG[@]:2}"
gone "$SOFT"

cleared "with_scripts: a soft stop as its run for the shares that synchronize starts: that run keeps it and moves nothing, and no move starts" yes synchronizeCache yes
soft_hook
with_scripts 1
ran 'before ' 'after '
cache_is sh sh/a.txt sh/b.txt
syslog_is "${SCRIPTS_LOG[@]:0:2}" "Mover Tuning: the run before Unraid's move was soft stopped" \
    'The move did not start: the Mover Tuning run before it, for the shares that synchronize, exited 1' "${SCRIPTS_LOG[@]:2}"
gone "$SOFT"
rm -f "$T/bin/dirname" "$T/hook.run"
hash -r

# mdcmd's hook: it fails to put the write method back after the moves, then asks the plugin's soft stop as the run for the
# shares that synchronize tries again, at its end
cleared "with_scripts: a soft stop as its run for the shares that synchronize ends: that run keeps it, and no move starts" yes \
    synchronizeCache yes enableTurbo yes
echo 'md_write_method="0"' >/var/local/emhttp/var.ini
mkdir -p /usr/local/sbin
rm -f "$T/mdcmd.failed"
# shellcheck disable=SC2016 # the stand-in expands its own $*
printf '#!/bin/bash\n[ "$*" = "set md_write_method 0" ] || exit 0\n[ -e %q ] || { touch %q; exit 1; }\nbash %q softstop >%q 2>&1\n' \
    "$T/mdcmd.failed" "$T/mdcmd.failed" "$AM" "$T/stop.out" >/usr/local/sbin/mdcmd
chmod 755 /usr/local/sbin/mdcmd
with_scripts 1
stop_out 'Soft Stop Requested'
ran 'before ' 'after '
syslog_is "${SCRIPTS_LOG[@]:0:2}" "Mover Tuning: the run before Unraid's move was soft stopped" \
    'The move did not start: the Mover Tuning run before it, for the shares that synchronize, exited 1' "${SCRIPTS_LOG[@]:2}"
check 'mdcmd failed once, then the run tried again' yes "$([ -e "$T/mdcmd.failed" ] && echo yes)"
held yes
gone "$SOFT"
rm -f /usr/local/sbin/mdcmd "$T/mdcmd.failed"

cleared 'with_scripts with a soft stop file an earlier run left: it goes, and the move runs' yes
touch "$SOFT"
with_scripts 0
array_is sh sh/a.txt sh/b.txt
syslog_is "${SCRIPTS_LOG[@]}"
gone "$SOFT"

cleared "age_mover status while with_scripts runs its before script: running, with with_scripts' pid" yes
script before 'sleep 30'
ws_start bash "$SM" sh
noted before
check 'status' "$(printf '%s\n' 'mover: running' "$WS_PID")" "$(bash "$AM" status 2>&1)"
bash "$AM" stop >/dev/null 2>&1
ws_ended 143 Terminated

cleared "with_scripts' hold naming a process that is no with_scripts: status, stop and softstop say nothing runs" yes
bg sleep sleep 30
echo $! >"$HOLD"
check 'status' 'mover: not running' "$(bash "$AM" status 2>&1)"
check 'stop' 'mover: not running' "$(bash "$AM" stop 2>&1)"
check 'softstop' "$(printf '%s\n' 'Soft Stop Requested' 'mover: not running')" "$(bash "$AM" softstop 2>&1)"
gone "$SOFT"
held no
alive 'the process the hold names' "$!" yes
kill $!
wait $! 2>/dev/null

cleared "a pid file a killed run left, its pid now another program's: status, softstop and stop say nothing runs, and the stop removes the file and leaves that program alone" yes
bg sleep sleep 30
echo $! >"$PIDF"
check 'status' 'mover: not running' "$(bash "$AM" status 2>&1)"
check 'softstop' "$(printf '%s\n' 'Soft Stop Requested' 'mover: not running')" "$(bash "$AM" softstop 2>&1)"
gone "$SOFT"
check 'stop' 'mover: not running' "$(bash "$AM" stop 2>&1)"
gone "$PIDF"
alive 'the program the pid file named' "$!" yes
kill $!
wait $! 2>/dev/null

cleared "dropStalePid removes a pid file naming the ended pid it is given, and an empty one still empty a second later; it keeps one naming a live mover, one written since with another pid, one written meanwhile, and any when its lock cannot be taken" yes
bash -c : &
wait $!
ended=$!
echo "$ended" >"$PIDF"
PIDFILE=$PIDF dropStalePid "$ended"
gone "$PIDF"
bg mover sleep 30
echo $! >"$PIDF"
PIDFILE=$PIDF dropStalePid "$!"
check 'the pid file naming a live mover still names it' "$!" "$(cat "$PIDF" 2>&1)"
kill $!
wait $! 2>/dev/null
echo "$!" >"$PIDF"
PIDFILE=$PIDF dropStalePid "$ended"
check 'the pid file written since still names its pid' "$!" "$(cat "$PIDF" 2>&1)"
: >"$PIDF"
PIDFILE=$PIDF dropStalePid ''
gone "$PIDF"
bg mover sleep 30
writer=$!
: >"$PIDF"
(sleep 0.3 && echo "$writer" >"$PIDF") &
PIDFILE=$PIDF dropStalePid ''
check 'the empty pid file written meanwhile names the mover' "$writer" "$(cat "$PIDF" 2>&1)"
kill "$writer"
wait "$writer" 2>/dev/null
rm -f "$PIDF"
echo "$ended" >"$T/nolock.pid"
mkdir "$T/nolock.pid.lock"
PIDFILE=$T/nolock.pid dropStalePid "$ended" 2>/dev/null
check 'with no lock, the stale pid file still names that pid' "$ended" "$(cat "$T/nolock.pid" 2>&1)"
rm -rf "$T/nolock.pid" "$T/nolock.pid.lock"

cleared "pause and resume with a pid file a killed run left, its pid now another program's: pause says no files move, and resume says nothing is paused and lets none of that program's processes go on" yes
# stand-ins live outside $T, whose path names age_mover
mkdir -p /tmp/mt_standin
ln -sf "$(command -v sleep)" /tmp/mt_standin/move
bg prog bash -c '/tmp/mt_standin/move 30 & wait'
OTHER=$!
for _ in $(seq 100); do child=$(pgrep -x move -P "$OTHER") && break; sleep 0.1; done
kill -STOP "$child"
echo "$OTHER" >"$PIDF"
echo "$OTHER 0" >/var/run/mover.moving
check 'pause' 'mover: not moving files' "$(bash "$AM" pause 2>&1)"
gone /var/run/mover.pause
echo "$OTHER" >/var/run/mover.pause
check 'resume' 'mover: not paused' "$(bash "$AM" resume 2>&1)"
check "that program's move process is still stopped" T "$(ps -o stat= -p "$child" | cut -c1)"
kill -CONT "$child"
kill "$OTHER" "$child"
wait "$OTHER" 2>/dev/null
rm -rf "$PIDF" /var/run/mover.moving /var/run/mover.pause /tmp/mt_standin

# its first step takes a pid file left before it over; one its move step leaves, killed with SIGKILL, stays
cleared "with_scripts in its after script and a pid file its killed move step left, its pid now another program's: status names with_scripts, the soft stop reaches it, and the stop ends it, removes the file and leaves that program alone" yes
script after 'sleep 30'
ws_start bash "$SM" sh
noted after
bg sleep sleep 30
OTHER=$!
echo "$OTHER" >"$PIDF"
check 'status' "$(printf '%s\n' 'mover: running' "$WS_PID")" "$(bash "$AM" status 2>&1)"
check 'softstop' 'Soft Stop Requested' "$(bash "$AM" softstop 2>&1)"
there "$SOFT"
rm -f "$SOFT"
bash "$AM" stop >"$T/stop.out" 2>&1
ws_ended 143 Terminated
stop_out 'mover: stopped'
ran 'before ' 'after '
array_is sh sh/a.txt sh/b.txt
gone "$HOLD"
gone "$PIDF"
alive 'the program the pid file named' "$OTHER" yes
kill "$OTHER"
wait "$OTHER" 2>/dev/null

# mover.php reads the hold too (the page's check=1, cron, the forced move, the stop): the real mover.php and moverProgress.php
# under run.sh's php, the plugin at Unraid's path (a link to this tree); Unraid's parse_plugin_cfg, mover and mdcmd are stand-ins
PHP=${MT_PHP:-$(command -v php)}
[ -n "$PHP" ] || { echo "test_scripts.sh: php is missing" >&2; exit 2; }
INSTALLED=/usr/local/emhttp/plugins/ca.mover.tuning
# however this file ends: a later test writing into the link would write into this tree
trap 'rm -rf "$INSTALLED" "${INSTALLED%/*}/dynamix" /usr/local/sbin/mover /usr/local/sbin/mdcmd' EXIT
rm -rf "$INSTALLED" && mkdir -p "${INSTALLED%/*}/dynamix/include" /usr/local/sbin && ln -s "$(cd "$PLUGIN" && pwd)" "$INSTALLED" || exit 2
cat >"${INSTALLED%/*}/dynamix/include/Wrappers.php" <<'EOF'
<?PHP
function parse_plugin_cfg($plugin)
{
    $saved = @parse_ini_file("/boot/config/plugins/$plugin/$plugin.cfg");
    return array_replace(parse_ini_file("/usr/local/emhttp/plugins/$plugin/default.cfg"), is_array($saved) === true ? $saved : []);
}
EOF
for s in mover mdcmd; do
    # shellcheck disable=SC2016 # the stand-in expands its own $*
    printf '#!/bin/bash\necho "%s $*" >>%q\n' "$s" "$T/calls" >"/usr/local/sbin/$s" && chmod 755 "/usr/local/sbin/$s"
done
# mover_php <arg>...: mover.php as cron and the plugin's mover run it; its output and stderr in $T/php.out
mover_php() { "$PHP" "$INSTALLED/mover.php" "$@" >"$T/php.out" 2>&1; }
php_out() { check "mover.php's output: ${*:-nothing}" "$( (($#)) && printf '%s\n' "$@")" "$(cat "$T/php.out" 2>&1)"; }
calls() { check "Unraid's mover and mdcmd were called: ${*:-never}" "$( (($#)) && printf '%s\n' "$@")" "$(cat "$T/calls" 2>/dev/null)"; }
# agree <state> <1|0>: the page's check=1 (its last line, as the page reads it: php prints a required file's #! line)
# and age_mover status both give that answer
# shellcheck disable=SC2016 # php expands its own $_GET
agree() {
    check "check=1 and age_mover status, $1" "$2 mover: $([ "$2" = 1 ] || echo 'not ')running" \
        "$(MOVER_PHP=$INSTALLED/mover.php "$PHP" -r '$_GET["check"] = "1"; require getenv("MOVER_PHP");' 2>&1 | tail -n 1) $(bash "$AM" status 2>&1 | head -n 1)"
}

cleared "mover.php's running check with no hold: a pid file counts while it names a live mover, as age_mover status reads it" yes
agree 'with nothing running' 0
bg mover sleep 30
echo $! >"$PIDF"
agree 'with a pid file naming a live mover' 1
kill $!
wait $! 2>/dev/null
agree 'with a pid file naming a mover that has ended' 0
bg sleep sleep 30
echo $! >"$PIDF"
agree 'with a pid file naming a program that is no mover' 0
kill $!
wait $! 2>/dev/null
bg age_mover sleep 30
printf ' %s \n99999999\n' $! >"$PIDF"
agree "with a pid file naming a Mover Tuning run among spaces, and a second line" 1
check 'status names its pid' "$(printf '%s\n' 'mover: running' "$!")" "$(bash "$AM" status 2>&1)"
check 'softstop reaches it' 'Soft Stop Requested' "$(bash "$AM" softstop 2>&1)"
there "$SOFT"
kill $!
wait $! 2>/dev/null
rm -f "$PIDF" "$SOFT"

cleared "mover.php's scheduled run with an empty pid file, as a run killed before writing its pid leaves one: the run starts and moves" yes
: >"$PIDF"
mover_php crond start
array_is sh sh/a.txt sh/b.txt
gone "$PIDF"

cleared "the plugin's stop of mover.php's scheduled run that empties a disk, Unraid's move with a file in hand, no after script set: the stop waits until that has moved" yes
emptying
in_hand
mover_php crond start &
scheduled=$!
written "$T/in_hand"
bash "$AM" stop >"$T/stop.out" 2>&1 &
stopper=$!
waiting
let_go
wait "$stopper" "$scheduled"
move_unhook
ran 'a file moved'
stop_out "${WAITED[@]}"
gone "$PIDF"

cleared "mover.php with a pid file a killed run left, its pid now another program's: moverProgress.php shows no run, the stop of Move now without the filters removes the file and leaves that program alone, and a scheduled run and the forced move go on" yes \
    movenow no
echo 'version="7.2.1"' >>/var/local/emhttp/var.ini
rm -f "$T/calls"
bg sleep sleep 30
OTHER=$!
echo "$OTHER" >"$PIDF"
check 'moverProgress.php shows no run' null "$("$PHP" "$INSTALLED/moverProgress.php" 2>&1)"
mover_php bash stop
php_out 'mover: not running'
calls
gone "$PIDF"
echo "$OTHER" >"$PIDF"
mover_php crond start
array_is sh sh/a.txt sh/b.txt
gone "$PIDF"
# the run took the file over; the forced move gets one of its own
echo "$OTHER" >"$PIDF"
mover_php force start
calls 'mover start'
alive 'the program the pid file named' "$OTHER" yes
kill "$OTHER"
wait "$OTHER" 2>/dev/null

cleared "mover.php's running check on holds naming an ended process, other programs, or a with_scripts at another path: as age_mover status reads them" yes
bash -c : &
wait $!
echo $! >"$HOLD"
agree 'with a hold naming an ended process' 0
for a0 in with_scripts.old my_with_scripts /x/with_scripts; do
    bg "$a0" sleep 30
    echo $! >"$HOLD"
    agree "with a hold naming a process run as $a0" "$([ "$a0" = /x/with_scripts ] && echo 1 || echo 0)"
    kill $!
    wait $! 2>/dev/null
done

cleared "mover.php while with_scripts runs its before script: a scheduled run and the forced move start nothing, and the stop of Move now without the filters ends the chain" yes \
    movenow no enableTurbo yes
echo 'version="7.2.1"' >>/var/local/emhttp/var.ini
script before 'sleep 30'
rm -f "$T/calls"
ws_start bash "$SM" sh
noted before
agree 'with with_scripts running its before script' 1
rm -f "$T/syslog"
mover_php crond start
php_out
syslog_is 'Cron + options: start' 'Mover already running'
rm -f "$T/syslog"
mover_php force start
php_out
syslog_is 'Mover already running'
calls
check 'the hold still names with_scripts' "$WS_PID" "$(cat "$HOLD" 2>&1)"
rm -f "$T/syslog"
mover_php bash stop
ws_ended 143 Terminated
php_out 'mover: stopped'
calls
ran 'before ' 'after '
cache_is sh sh/a.txt sh/b.txt
syslog_is "ionice -c 2 -n 0 nice -n 0 $INSTALLED/age_mover stop" 'Before script finished with result: 143' \
    'Mover Tuning: the move did not start: it was stopped' "${SCRIPTS_LOG[@]:2}"
gone "$HOLD"

scripts_case "mover.php's stop with Move now without the filters, of a Mover Tuning run in its before script: age_mover's stop ends it, and the after script runs" \
    movenow no
echo 'version="7.2.1"' >>/var/local/emhttp/var.ini
script before 'sleep 30'
rm -f "$T/calls"
start_run
noted before
mover_php bash stop
ended 143 Terminated
check "the stop said it stopped" 'mover: stopped' "$(tail -n 1 "$T/php.out")"
calls
ran "before $RUN" "after $RUN"
cache_is sh sh/a.txt sh/b.txt
gone "$PIDF"

cleared "mover.php's stop with Move now without the filters, of the plugin's per-share Move left without its hold (with_scripts killed): age_mover's stop ends it" yes \
    movenow no
echo 'version="7.2.1"' >>/var/local/emhttp/var.ini
rm -f "$T/calls"
# its command line as share_mover's own: mover <the plugin's folder>/share_mover <share>
mkdir -p /tmp/mt_standin/ca.mover.tuning
printf '#!/bin/bash\nsleep 30\n' >/tmp/mt_standin/ca.mover.tuning/share_mover
bg mover bash /tmp/mt_standin/ca.mover.tuning/share_mover sh
SHARE=$!
echo "$SHARE" >"$PIDF"
mover_php bash stop
check "the stop said it stopped" 'mover: stopped' "$(tail -n 1 "$T/php.out")"
calls
alive 'the per-share Move' "$SHARE" no
wait "$SHARE" 2>/dev/null
gone "$PIDF"
rm -rf /tmp/mt_standin

cleared "mover.php's stop with Move now without the filters, of a Mover Tuning run started by the plugin's age_mover link: age_mover's stop ends it" yes \
    movenow no
echo 'version="7.2.1"' >>/var/local/emhttp/var.ini
rm -f "$T/calls"
# its command line as age_mover's own when started as `age_mover start`: mover /usr/local/sbin/age_mover start
mkdir -p /tmp/mt_standin/sbin
printf '#!/bin/bash\nsleep 30\n' >/tmp/mt_standin/sbin/age_mover
bg mover bash /tmp/mt_standin/sbin/age_mover start
CLI=$!
echo "$CLI" >"$PIDF"
mover_php bash stop
check "the stop said it stopped" 'mover: stopped' "$(tail -n 1 "$T/php.out")"
calls
alive 'the run' "$CLI" no
wait "$CLI" 2>/dev/null
gone "$PIDF"
rm -rf /tmp/mt_standin

cleared "mover.php's stop with Move now without the filters, of Unraid's own mover: Unraid's stop, as before" yes movenow no
echo 'version="7.2.1"' >>/var/local/emhttp/var.ini
rm -f "$T/calls"
bg mover sleep 30
echo $! >"$PIDF"
mover_php bash stop
php_out
calls 'mover stop'
kill $!
wait $! 2>/dev/null

# moverProgress.php spells the soft stop's path itself: it must be cfg.sh's
cleared "moverProgress.php: a soft stop asked of a run moving files takes its Pause away" yes
bg mover sleep 30
echo $! >"$PIDF"
echo "$! 0" >/var/run/mover.moving
check 'before the soft stop, Pause is offered' '"moving":true' "$("$PHP" "$INSTALLED/moverProgress.php" 2>&1 | grep -o '"moving":[a-z]*')"
touch "$SOFT"
check 'after it, it is not' '"moving":false' "$("$PHP" "$INSTALLED/moverProgress.php" 2>&1 | grep -o '"moving":[a-z]*')"
kill $!
wait $! 2>/dev/null

rm -f /var/run/mover.moving "$T/calls" "$T/php.out"
# the Stop button: moverProgress.php offers it for a Mover Tuning run at any step, and moverPause.php asks for the soft stop
progress() { "$PHP" "$INSTALLED/moverProgress.php" 2>&1 | grep -oE '"(stoppable|stopping)":[a-z]*' | paste -sd ' '; }
# shellcheck disable=SC2016 # php expands its own $_POST
press() { MOVER_PHP=$INSTALLED/moverPause.php "$PHP" -r '$_POST["action"] = $argv[1]; require getenv("MOVER_PHP");' "$1" >/dev/null 2>&1; }
cleared "the Stop button, of a paused Mover Tuning run that is not moving files yet" yes
mkdir -p /tmp/mt_standin/sbin
printf '#!/bin/bash\nsleep 30\n' >/tmp/mt_standin/sbin/age_mover
bg mover bash /tmp/mt_standin/sbin/age_mover start
RUN=$!
echo "$RUN" >"$PIDF"
echo "$RUN" >/var/run/mover.pause
check 'Stop is offered' '"stoppable":true "stopping":false' "$(progress)"
press nonsense
check 'an unknown action asks for nothing' '"stoppable":true "stopping":false' "$(progress)"
press softstop
check 'pressed, it shows as stopping' '"stoppable":true "stopping":true' "$(progress)"
# from the press on: with_scripts' forgetrecord, which holds the pid file too, ends without closeRun
held yes
gone /var/run/mover.pause
alive 'the run, which ends itself' "$RUN" yes
{ pkill -P "$RUN"; kill "$RUN"; wait "$RUN"; } 2>/dev/null
rm -rf /tmp/mt_standin "$SOFT"

cleared "the Stop button, of Unraid's own mover: not offered, and a press leaves no soft stop file" yes
bg mover sleep 30
echo $! >"$PIDF"
check 'Stop is not offered' '"stoppable":false "stopping":false' "$(progress)"
press softstop
gone "$SOFT"
held no
kill $!
wait $! 2>/dev/null

rm -rf "${ROOTS[@]}" /boot/config /var/local/emhttp /usr/local/emhttp/state /etc/unraid-version "$PIDF" "$PIDF.lock" "$HOLD" "$SOFT" "$WDFROM" "$T/scripts" \
    "$T/bin/logger" "$T/bin/rsync" "$T/logs" "$T/stop.out" "$T/start.out" "$T/start.rc" "$T/before.pid" "$T/child.pid" "$T/move.pid" "$T/terms" \
    "$T/started" "$T/first" "$T/listed" "$T/second"
finish
