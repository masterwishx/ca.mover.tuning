#!/bin/bash
# shellcheck disable=SC1091 # lib.sh is sourced from this folder
# Pause and Resume of a run with_scripts started, Unraid's mover or a share's own Move, and the stops of a paused one: the real
# age_mover pause, its holder, resume and stop, and the real share_mover, on stand-ins of Unraid's mover and move.
. "$(dirname "$0")/lib.sh"
unraid_paths
WS=$PLUGIN/with_scripts PIDF=/var/run/mover.pid STARTED=$T/started MOVED=$T/moved MOVER=$T/scripts/mover
# pause starts its holder at Unraid's path; however this file ends, the link goes: a later test would write into this tree
INSTALLED=/usr/local/emhttp/plugins/ca.mover.tuning
trap 'rm -rf "$INSTALLED"' EXIT
rm -rf "$INSTALLED" && mkdir -p "${INSTALLED%/*}" "$T/scripts" && ln -s "$(cd "$PLUGIN" && pwd)" "$INSTALLED" || exit 2
echo 'version="7.4.1"' >/etc/unraid-version
# move takes $TENTHS tenths of a second a file, and a TERM does not cut the file in hand short, as shfs finishes it
cat >"$T/scripts/move" <<EOF
#!/bin/bash
trap '' TERM
while read -r n; do
    echo "\$n" >>"$STARTED"
    for _ in \$(seq "\$TENTHS"); do sleep 0.1; done
    echo "\$n" >>"$MOVED"
done
EOF
chmod 755 "$T/scripts/move"
# the moves of FILES files: Unraid 7.4's mover starts a move a file, earlier ones give one move the whole share
# shellcheck disable=SC2016 # the stand-in expands its own $n
EACH='for n in $(seq "$FILES"); do echo "$n" | "${0%/*}/move"; sleep 0.05; done'
# shellcheck disable=SC2016 # as above
ONE='seq "$FILES" | "${0%/*}/move"'

# paused <case> <EACH's or ONE's moves>: the mover under with_scripts, paused once its second file has started. With share_mover
# for the moves, the real one on a share of FILES entries, its folder included
paused() {
    local cmd=(bash "$MOVER")
    share "$1" yes
    if [ "$2" = share_mover ]; then
        cmd=("$PLUGIN/share_mover" sh)
        mkdir /mnt/cache/sh && (cd /mnt/cache/sh && seq 2 "$FILES" | xargs touch)
    fi
    rm -f "$PIDF" /var/run/mover.pause "$T/stop.out"
    : >"$STARTED" && : >"$MOVED"
    printf '#!/bin/bash\necho $$ >%q\ntrap "rm -f %q" EXIT\ntrap "exit 143" HUP INT TERM\n%s\n' "$PIDF" "$PIDF" "$2" >"$MOVER"
    (cd "$T/cwd" && exec bash "$WS" "${cmd[@]}") >"$T/out" 2>"$T/err" &
    WS_PID=$!
    for _ in $(seq 100); do [ "$(wc -l <"$STARTED")" -lt 2 ] || break; sleep 0.1; done
    pause_holds
}
# pause_holds: the pause is taken, and no file moves once the run is held (5 s at most) and its file in hand had time to end
pause_holds() {
    local n
    check 'the pause' 'mover: paused' "$(bash "$AM" pause 2>&1)"
    for _ in $(seq 50); do ps -o stat= -p "$(cat "$PIDF" 2>/dev/null)" 2>/dev/null | grep -q '^T' && break; sleep 0.1; done
    sleep 0.5
    n=$(wc -l <"$MOVED")
    sleep 1
    check 'files are left, and none moves' "yes $n" "$([ "$n" -lt "$FILES" ] && echo yes) $(wc -l <"$MOVED")"
}
# goes_on: after Resume the run moves every file and ends by itself
goes_on() {
    check 'the resume' 'mover: resumed' "$(bash "$AM" resume 2>&1)"
    ended 0
    check 'every file moved' "$FILES" "$(wc -l <"$MOVED")"
}
# ended <exit status>: with_scripts' own once it ends (at most 30 s, then it is killed), and no process is left stopped
ended() {
    for _ in $(seq 300); do kill -0 "$WS_PID" 2>/dev/null || break; sleep 0.1; done
    kill -KILL "$WS_PID" 2>/dev/null
    wait "$WS_PID" 2>/dev/null
    check "with_scripts exited $1" "$1" "$?"
    check 'nothing is left stopped' '' "$(ps -A -o stat=,args= | awk '/^T/')"
}

export FILES=60 TENTHS=0
paused "a move a file: a pause holds the run, as does one right after Resume, which lets it go on with its holder killed too" "$EACH"
bash "$AM" resume >/dev/null 2>&1
pause_holds
pkill -KILL -f 'age_mover holdmoves'
goes_on

FILES=20 TENTHS=1
paused 'one move for the whole share: a pause holds it, and Resume lets it go on' "$ONE"
goes_on

FILES=60 TENTHS=0
paused "Unraid 7.4's stop of a paused run, a TERM to it alone, ends it before the KILL 2 s later" "$EACH"
unraid_stop
ended 143

# as EACH's pause between two moves: a holder that looks for a move alone meets none
standin stat 'case "$*" in *%d:%i:%h*) sleep 0.05 ;; esac'
move_hook "exec $(printf %q "$T/scripts/move")"
paused "a share's own Move, a move a file too: a pause holds it, and Unraid 7.4's stop then ends it before the KILL" share_mover
n=$(wc -l <"$MOVED")
unraid_stop
ended 143
check 'after the stop at most the file in hand moved' yes "$([ $(($(wc -l <"$MOVED") - n)) -le 1 ] && echo yes)"
move_unhook
rm "$T/bin/stat"

FILES=9 TENTHS=25
paused "the plugin's stop of a paused run ends it once its file in hand has moved" "$EACH"
bash "$AM" stop >"$T/stop.out" 2>&1
check 'the stop said it stopped' 'mover: stopped' "$(tail -n 1 "$T/stop.out")"
ended 143
check 'the files moved: the one before the pause and the one in hand' 2 "$(wc -l <"$MOVED")"

rm -rf "${ROOTS[@]}" /boot/config /var/local/emhttp /usr/local/emhttp/state /etc/unraid-version "$PIDF" "$PIDF.lock" /var/run/mover.pause \
    /var/run/mover.with_scripts.pid "$T/scripts" "$STARTED" "$MOVED" "$T/stop.out"
finish
