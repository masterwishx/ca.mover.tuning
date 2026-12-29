#!/bin/bash
# shellcheck disable=SC2034 # the settings set here are read by age_mover's functions
# `age_mover restorecopies`: each synchronized copy out of the shares whose file is missing from its share, as after a pool is
# lost, goes back into it. The real command, on Unraid's paths; /mnt/user is a link to the one storage the shares show.
. "$(dirname "$0")/lib.sh"
. "$HERE/record_lib.sh"
. "$HERE/copies_lib.sh"
unraid_paths
printf '#!/bin/bash\n:\n' >"$T/bin/logger" && chmod 755 "$T/bin/logger"
echo 'version="7.2.0"' >/etc/unraid-version
export MOVER_RUN_METHOD=cron
SYNC_RECORD=$(sed -n 's/^SYNC_RECORD="\(.*\)"$/\1/p' "$AM")
DAY='2024-05-06 07:08:09.123456789'

# lost <case> [key value]...: share sh, whose pool was removed from the server: the shares show what disk1 holds
lost() {
    share "$1" yes loggingFolder "$T/logs" "${@:2}"
    rm -rf /mnt/cache /mnt/user /boot/config/pools/*.cfg /boot/ca.mover.tuning "$T/logs" "${SYNC_RECORD%/*}" "$NOTIFY_LOG" "$NOTIFY_LOG.links" \
        /var/run/moversoft.stop
    together
    mkdir -m 700 "${SYNC_RECORD%/*}"
    mkdir -p /mnt/disk1/sh
    shown_from disk1
    echo /mnt/user >>"$T/mounts"
}
# out_of <disk> <share/path>...: a synchronized copy out of its share there, which holds its own name, and its record line
out_of() {
    local on=$1 p at
    shift
    for p; do
        at=/mnt/$on/$OUT/$p
        mkdir -p "${at%/*}" && printf '%s\n' "$p" >"$at" && touch -d "$DAY" "$at"
        printf '%s|user0/%s\n' "$(stat -c '%s|%.9Y|%.9Z' "$at")" "$p" >>"$SYNC_RECORD"
    done
}
# restore [exit status]: the real command; its output is the log
restore() {
    (cd "$T/cwd" && exec bash "$AM" restorecopies) >"$T/out" 2>"$T/err"
    check "it exited ${1:-0}" "${1:-0}" "$?"
    check "it wrote nothing on stderr" "" "$(cat "$T/err")"
    cat "$T/out" >"$MOVER_LOG"
    check "no pid file is left" no "$([ -e /var/run/mover.pid ] && echo yes || echo no)"
    no_part
}
# disk <disk> [path]...: exactly these names on it, the folder of the copies aside
disk() {
    local d=$1
    shift
    check "$d holds exactly${*:+ $*}" "$( (($#)) && printf '%s\n' "$@" | LC_ALL=C sort)" "$(tree "$d" | grep -vxF -- "$OUT")"
}
sent() { check "notices" "$1" "$(cat "$NOTIFY_LOG" 2>/dev/null)"; }

lost "the pool is gone: each copy goes back into its share, and the record names it as restored, on the flash drive too"
out_of disk1 sh/a.txt sh/d/b.txt
mkdir -p /mnt/disk1/sh/d
touch -d @1400000000 /mnt/disk1/sh/d
mkdir -p /boot/ca.mover.tuning && gzip -c "$SYNC_RECORD" >/boot/ca.mover.tuning/sync.record.gz
touch -d '-1 hour' /boot/ca.mover.tuning/sync.record.gz
restore
disk disk1 sh sh/a.txt sh/d sh/d/b.txt
content_is /mnt/disk1/sh/d/b.txt sh/d/b.txt
check "the file has its copy's date" "$DAY" "$(date -d "@$(stat -c %.9Y /mnt/disk1/sh/a.txt)" '+%F %T.%N')"
check "the folder keeps its date" 1400000000 "$(stat -c %Y /mnt/disk1/sh/d)"
recorded .restored/user0/sh/a.txt .restored/user0/sh/d/b.txt
check "the flash drive's copy is the same" "$(cat "$SYNC_RECORD")" "$(gzip -dc /boot/ca.mover.tuning/sync.record.gz)"
log_has 'Put back "/mnt/disk1/sh/a.txt"'
sent 'normal|2 synchronized files put back into their shares.'

lost "a folder missing from the share is made as the folder it goes in"
out_of disk1 sh/d/e/a.txt
chown 99:100 /mnt/disk1/sh && chmod 2770 /mnt/disk1/sh
restore
disk disk1 sh sh/d sh/d/e sh/d/e/a.txt
check "its owner and mode" "99:100 2770" "$(stat -c '%u:%g %a' /mnt/disk1/sh/d/e)"

lost "a file the share still shows keeps its copy where it is; one deleted goes back"
mk cache sh/a.txt
rm /mnt/user && shown_from cache
out_of disk1 sh/a.txt sh/b.txt
restore
holds cache sh sh/a.txt
content_is /mnt/cache/sh/a.txt x
disk disk1 "$OUT/sh" "$OUT/sh/a.txt" sh sh/b.txt
recorded user0/sh/a.txt .restored/user0/sh/b.txt
sent 'normal|1 synchronized files put back into their shares.'

lost "nothing is missing from the shares"
mk disk1 sh/a.txt
out_of disk1 sh/a.txt
restore
content_is /mnt/disk1/sh/a.txt x
sent 'normal|No synchronized file was missing from its share.'

lost "of two copies of a file, on two disks, the newer goes back"
out_of disk1 sh/a.txt
out_of disk2 sh/a.txt
touch -d '2024-05-07' "/mnt/disk2/$OUT/sh/a.txt"
restore
disk disk1 "$OUT/sh" "$OUT/sh/a.txt" sh
disk disk2 sh sh/a.txt
sent 'normal|1 synchronized files put back into their shares.'

lost "the newer of two cannot go back: the older does not take its place"
out_of disk1 sh/f/a.txt
out_of disk2 sh/f/a.txt
touch -d '2024-05-07' "/mnt/disk2/$OUT/sh/f/a.txt"
mk disk2 sh/f
restore 1
disk disk1 "$OUT/sh" "$OUT/sh/f" "$OUT/sh/f/a.txt" sh
disk disk2 "$OUT/sh" "$OUT/sh/f" "$OUT/sh/f/a.txt" sh sh/f
log_has '0 synchronized files put back into their shares, 1 could not be.'

lost "a copy on another pool goes back there"
: >/boot/config/pools/other.cfg
mkdir -p "/mnt/other/$OUT/sh" && echo o >"/mnt/other/$OUT/sh/o.txt"
printf '%s|other/sh/o.txt\n' "$(stat -c '%s|%.9Y|%.9Z' "/mnt/other/$OUT/sh/o.txt")" >"$SYNC_RECORD"
restore
disk other sh sh/o.txt
recorded .restored/other/sh/o.txt

lost "what is on the way to a file's place stays, and so does its copy; nothing goes through a link"
out_of disk1 sh/f/a.txt sh/l/b.txt sh/c.txt
mk disk1 sh/f other/keep.txt
ln -s ../other /mnt/disk1/sh/l
restore 1
disk disk1 "$OUT/sh" "$OUT/sh/f" "$OUT/sh/f/a.txt" "$OUT/sh/l" "$OUT/sh/l/b.txt" other other/keep.txt sh sh/c.txt sh/f sh/l
content_is /mnt/disk1/sh/f x
recorded user0/sh/f/a.txt user0/sh/l/b.txt .restored/user0/sh/c.txt
log_has "Warning: could not put \"/mnt/disk1/$OUT/sh/f/a.txt\" back at \"/mnt/disk1/sh/f/a.txt\" (something else is in the place of its folder in the share)"
log_has "back at \"/mnt/disk1/sh/l/b.txt\" (a link is in the place of its folder in the share)"
sent "$(notice_text warning '1 synchronized files put back into their shares. 1 problem: 2 synchronized files could not be put back into their shares.' \
    '• 2 synchronized files could not be put back into their shares' '' "$DETAILS")"

lost "no share is made anew for the copies of one that is gone"
out_of disk1 old/a.txt
restore 1
disk disk1 "$OUT/old" "$OUT/old/a.txt" sh
log_has '(there is no share old: create it, then restore again)'

lost "a link goes back as a link, and the names of a hardlinked file stay one file"
out_of disk1 sh/a.txt
ln "/mnt/disk1/$OUT/sh/a.txt" "/mnt/disk1/$OUT/sh/b.txt"
ln -s nowhere "/mnt/disk1/$OUT/sh/l"
restore
disk disk1 sh sh/a.txt sh/b.txt sh/l
one_file /mnt/disk1/sh/a.txt /mnt/disk1/sh/b.txt
check "the link leads where it did" nowhere "$(readlink /mnt/disk1/sh/l)"

lost "a share that is a file system of its own: its copies are copied back, a hardlinked file as one"
apart
out_of disk1 sh/a.txt
ln "/mnt/disk1/$OUT/sh/a.txt" "/mnt/disk1/$OUT/sh/b.txt"
restore
disk disk1 sh sh/a.txt sh/b.txt
one_file /mnt/disk1/sh/a.txt /mnt/disk1/sh/b.txt
content_is /mnt/disk1/sh/a.txt sh/a.txt

lost "a stop in the middle of such a copy leaves no part of it, and its copy where it was"
apart
out_of disk1 sh/a.txt
# shellcheck disable=SC2016 # the stand-in expands its own
standin cp 'kill -TERM "$(cat /var/run/mover.pid)"; echo part >"${*: -1}"; sleep 1'
restore 143
disk disk1 "$OUT/sh" "$OUT/sh/a.txt" sh
content_is "/mnt/disk1/$OUT/sh/a.txt" sh/a.txt
recorded user0/sh/a.txt

lost "the log names 100 files, and as many copies that could not go back; the notice counts them all"
mapfile -t many < <(printf 'sh/%s.txt\n' {1..101}; printf 'sh/f/%s.txt\n' {1..101})
out_of disk1 "${many[@]}"
mk disk1 sh/f
restore 1
log_count 100 'Put back "'
log_count 100 'Warning: could not put "'
log_has 'Also not put back: 1 more copies, not listed'
log_has '101 synchronized files put back into their shares, 101 could not be.'

lost "a soft stop ends it after the file in hand"
out_of disk1 sh/a.txt sh/b.txt
standin mv 'touch /var/run/moversoft.stop'
restore
check "one of the two is back" 1 "$(tree disk1/sh | wc -l)"
check "one is not" 1 "$(tree "disk1/$OUT/sh" | wc -l)"
sent "$(notice_text warning '1 synchronized files put back into their shares. 1 problem: Stopped before its end: restore again for the rest.' \
    '• Stopped before its end: restore again for the rest' '' "$DETAILS")"

lost "Test Mode changes nothing" testmode yes
out_of disk1 sh/a.txt
restore
disk disk1 "$OUT/sh" "$OUT/sh/a.txt" sh
recorded user0/sh/a.txt
log_has 'TEST MODE: Would put back "/mnt/disk1/sh/a.txt"'
sent 'warning|TEST MODE: 1 synchronized files would be put back into their shares.'

lost "a folder of copies that cannot be read: what could be read goes back, and the rest is told"
out_of disk1 sh/a.txt
# shellcheck disable=SC2016
standin find 'case "$*" in *'"$OUT"'*) echo "find: /mnt/disk2: Input/output error" >&2; "$(PATH=${PATH#*:} command -v find)" "$@"; exit 1 ;; esac'
restore 1
rm "$T/bin/find" && hash -r
disk disk1 sh sh/a.txt
log_has 'find: /mnt/disk2: Input/output error'
sent "$(notice_text warning '1 synchronized files put back into their shares. 1 problem: Some copies could not be read.' '• Some copies could not be read' '' "$DETAILS")"

lost "with no room for the list of copies, it does not say that nothing is missing"
out_of disk1 sh/a.txt
standin mktemp '[ $# -gt 0 ] || { echo "mktemp: No space left on device" >&2; exit 1; }'
restore 1
rm "$T/bin/mktemp" && hash -r
log_has 'mktemp: No space left on device'
sent "$(notice_text warning '0 synchronized files put back into their shares. 1 problem: Some copies could not be read.' '• Some copies could not be read' '' "$DETAILS")"

lost "the sync record cannot be read: the files go back, and the notice says what is not kept"
out_of disk1 sh/a.txt
rm "$SYNC_RECORD" && mkdir "$SYNC_RECORD"
restore
disk disk1 sh sh/a.txt
sent "$(notice_text warning '1 synchronized files put back into their shares. 1 problem: Sync record cannot be read or updated: if the old pool comes back, a file you edit after this restore can be replaced.' \
    '• Sync record cannot be read or updated: if the old pool comes back, a file you edit after this restore can be replaced' '' "$DETAILS")"

lost "the array is stopped"
out_of disk1 sh/a.txt
unmounted /mnt/user
restore 5
disk disk1 "$OUT/sh" "$OUT/sh/a.txt" sh
sent "$(notice_text warning 'Mover Tuning did not start. 1 problem: /mnt/user is not mounted: no file was put back.' \
    '• /mnt/user is not mounted: no file was put back' '' "$DETAILS")"

lost "its settings file is missing"
out_of disk1 sh/a.txt
rm "$CFG"
restore 3
disk disk1 "$OUT/sh" "$OUT/sh/a.txt" sh

lost "another run is moving files"
out_of disk1 sh/a.txt
bash -c 'exec -a mover sleep 60' & other=$!
sleep 0.5
echo "$other" >/var/run/mover.pid
(cd "$T/cwd" && exec bash "$AM" restorecopies) >"$T/out" 2>&1
check "it exited 1" 1 "$?"
check "it said why" "mover: already running" "$(cat "$T/out")"
check "the pid file is the run's" "$other" "$(cat /var/run/mover.pid)"
kill "$other" && rm /var/run/mover.pid
disk disk1 "$OUT/sh" "$OUT/sh/a.txt" sh

# run_again: a run with pool cache there, on which files are kept and synchronized
run_again() {
    : >/boot/config/pools/cache.cfg
    rm -rf /mnt/user0 && ln -s disk1 /mnt/user0
    (cd "$T/cwd" && exec bash "$AM" start) >"$T/out" 2>"$T/err"
    check "the run exited 0" 0 "$?"
    cat "$T/out" >"$MOVER_LOG"
}
KEEP='synchronizeCache yes movingThreshold 95 freeingThreshold 95'

# shellcheck disable=SC2086 # KEEP is key and value pairs
lost "a run with a new pool of the same name then leaves what went back in the share" $KEEP
out_of disk1 sh/a.txt sh/b.txt
printf 'cache|1500000000.000000000||user0/sh\n' >>"$SYNC_RECORD"
restore
mk cache sh/new.txt
run_again
check "share sh on the array holds what went back" "a.txt b.txt" "$(tree disk1/sh | paste -sd' ')"
check "the new file's copy is out of the share" "new.txt" "$(tree "disk1/$OUT/sh" | paste -sd' ')"

# back [setting value]...: files a, b and c are restored, b is edited in the share, and the pool with all three is there again
back() {
    lost "$NAME" "$@"
    out_of disk1 sh/a.txt sh/b.txt sh/c.txt
    restore
    mkdir -p /mnt/cache/sh && cp -p /mnt/disk1/sh/{a,b,c}.txt /mnt/cache/sh
    echo edited >/mnt/disk1/sh/b.txt
}
# edited_stays <what it was not>: both files named b are as they were, and the log says why
edited_stays() {
    content_is /mnt/disk1/sh/b.txt edited
    content_is /mnt/cache/sh/b.txt "${2-sh/b.txt}"
    log_has "Not $1: something else is already at \"/mnt/user0/sh/b.txt\", edited since it was restored; move it aside to"
}

NAME="the pool was only not mounted: with it back, a run takes the copies out again, all but one edited in between"
# shellcheck disable=SC2086
back $KEEP
run_again
edited_stays synchronized
check "it alone stays in the share" "b.txt" "$(tree disk1/sh | paste -sd' ')"
check "the others are out of it" "a.txt c.txt" "$(tree "disk1/$OUT/sh" | paste -sd' ')"
recorded .restored/user0/sh/b.txt user0/sh/a.txt user0/sh/c.txt
log_has '1 files were not synchronized: something else is already in their place'

CASE="the pool's own file changes later: the edited one still stays, until it is moved aside"
echo later >/mnt/cache/sh/b.txt
run_again
edited_stays synchronized later
mv /mnt/disk1/sh/b.txt /mnt/disk1/sh/mine.txt
run_again
content_is "/mnt/disk1/$OUT/sh/b.txt" later
check "the file moved aside is the share's" "mine.txt" "$(tree disk1/sh | paste -sd' ')"
recorded user0/sh/a.txt user0/sh/b.txt user0/sh/c.txt

NAME="a file not edited since is the pool's to replace"
# shellcheck disable=SC2086
back $KEEP
echo later >/mnt/cache/sh/a.txt
run_again
content_is "/mnt/disk1/$OUT/sh/a.txt" later

NAME="Test Mode says the same of the edited one"
# shellcheck disable=SC2086
back $KEEP
echo later >/mnt/cache/sh/b.txt
sed -i 's/^testmode=.*/testmode="yes"/;t;$a testmode="yes"' /boot/config/plugins/ca.mover.tuning/ca.mover.tuning.cfg
run_again
edited_stays synchronized later

for on in "yes rsync" "no rsync" "yes move" "no move"; do
    NAME="the files are due to move, Synchronize ${on% *}, tool ${on#* }: the edited one stays, and so does the pool's"
    back synchronizeCache "${on% *}" movefilesTool "${on#* }" movingThreshold 0 freeingThreshold 0
    run_again
    edited_stays moved
    content_is /mnt/disk1/sh/a.txt sh/a.txt
    left=b.txt
    # Unraid's move skips a file already at its place; a share that synchronizes has rsync take the row
    [ "$on" != "no move" ] || left="a.txt b.txt c.txt"
    check "still on the pool" "$left" "$(tree cache/sh | paste -sd' ')"
done

NAME="the share's Primary is another pool now, and the old one is back: its misplaced file does not replace the edited one"
back synchronizeCache yes rebalanceShares yes movingThreshold 0 freeingThreshold 0
: >/boot/config/pools/other.cfg
mkdir -p /mnt/other/sh && echo /mnt/other >>"$T/mounts"
printf '%s\n' 'shareUseCache="yes"' 'shareCachePool="other"' >/boot/config/shares/sh.cfg
run_again
edited_stays moved

for due in "95 rsync" "0 rsync" "0 move"; do
    NAME="a file not edited since, whose pool file is now an older one, at a threshold of ${due% *}%, tool ${due#* }: the pool's takes its place"
    back synchronizeCache yes movefilesTool "${due#* }" movingThreshold "${due% *}" freeingThreshold "${due% *}"
    echo older >/mnt/cache/sh/a.txt && touch -d "$OLD" /mnt/cache/sh/a.txt
    # synchronized since that date, so that the file's own date does not have it copied
    sed -i 's/^lastCacheSync=.*/lastCacheSync="1700000000"/;t;$a lastCacheSync="1700000000"' /boot/config/plugins/ca.mover.tuning/ca.mover.tuning.cfg
    run_again
    at=/mnt/disk1/sh
    [ "${due% *}" = 0 ] || at=/mnt/disk1/$OUT/sh
    content_is "$at/a.txt" older
done

# shellcheck disable=SC2086
lost "of a hardlinked file, one name was restored and the other is a file saved in the share since: neither is replaced" $KEEP
out_of disk1 sh/a.txt
restore
echo mine >/mnt/disk1/sh/b.txt
mkdir -p /mnt/cache/sh && echo older >/mnt/cache/sh/a.txt && touch -d "$OLD" /mnt/cache/sh/a.txt && ln /mnt/cache/sh/{a,b}.txt
sed -i 's/^lastCacheSync=.*/lastCacheSync="1700000000"/;t;$a lastCacheSync="1700000000"' /boot/config/plugins/ca.mover.tuning/ca.mover.tuning.cfg
run_again
content_is /mnt/disk1/sh/b.txt mine
content_is /mnt/disk1/sh/a.txt sh/a.txt
log_has 'files were not synchronized: something else is already in their place'

NAME="the pool's file changes while its sync replaces the restored one: the next run copies it, and calls nothing edited"
# shellcheck disable=SC2086
back $KEEP
rm /mnt/{disk1,cache}/sh/{b,c}.txt
echo later >/mnt/cache/sh/a.txt
rm -f "$T/torn"
# shellcheck disable=SC2016 # the stand-in expands its own
standin rsync '"$(PATH=${PATH#*:} command -v rsync)" "$@"; rc=$?; [ -e '"$T"'/torn ] || { : >'"$T"'/torn; echo more >>/mnt/cache/sh/a.txt; }; exit $rc'
run_again
rm "$T/bin/rsync" && hash -r
check "the first run's copy was torn" yes "$([ -e "$T/torn" ] && echo yes)"
run_again
log_lacks 'edited since it was restored'
content_is "/mnt/disk1/$OUT/sh/a.txt" later more

for due in 95 0; do
    NAME="a transfer onto a file not edited since fails, at a threshold of $due%: the file stays the pool's to replace"
    back synchronizeCache yes movingThreshold "$due" freeingThreshold "$due"
    rm /mnt/{disk1,cache}/sh/{b,c}.txt
    echo older >/mnt/cache/sh/a.txt && touch -d "$OLD" /mnt/cache/sh/a.txt
    sed -i 's/^lastCacheSync=.*/lastCacheSync="1700000000"/;t;$a lastCacheSync="1700000000"' /boot/config/plugins/ca.mover.tuning/ca.mover.tuning.cfg
    # shellcheck disable=SC2016
    standin rsync 'case "$*" in *--version*) ;; *) echo "rsync: write failed: No space left on device (28)" >&2; exit 11 ;; esac'
    run_again
    rm "$T/bin/rsync" && hash -r
    log_has 'No space left on device'
    content_is /mnt/cache/sh/a.txt older
    run_again
    log_lacks 'something else is already at'
    content_is "$([ "$due" = 0 ] && echo /mnt/disk1/sh/a.txt || echo "/mnt/disk1/$OUT/sh/a.txt")" older
done

# shellcheck disable=SC2086
lost "a stop right after a copy is back leaves it noted as restored" $KEEP
out_of disk1 sh/a.txt
# shellcheck disable=SC2016
standin mv '"$(PATH=${PATH#*:} command -v mv)" "$@"; rc=$?; kill -TERM "$(cat /var/run/mover.pid)"; sleep 0.3; exit $rc'
restore 143
rm "$T/bin/mv" && hash -r
content_is /mnt/disk1/sh/a.txt sh/a.txt
mkdir -p /mnt/cache/sh && echo later >/mnt/cache/sh/a.txt
echo edited >/mnt/disk1/sh/a.txt
run_again
content_is /mnt/disk1/sh/a.txt edited

lost "a folder on a later disk alone is made on the copy's disk with its owner and mode, though the share then shows the new one"
out_of disk1 sh/d/a.txt
rm /mnt/user && mkdir -p /mnt/user/sh/d && chown 99:100 /mnt/user/sh/d && chmod 2770 /mnt/user/sh/d
# as Unraid's shares do: the folder of the first disk that has it is the one shown, with that one's owner and mode
# shellcheck disable=SC2016
standin mkdir '[[ "${*: -1}" != /mnt/disk1/sh/d ]] || { chown 0:0 /mnt/user/sh/d; chmod 00755 /mnt/user/sh/d; }'
restore
rm "$T/bin/mkdir" && hash -r
check "its owner and mode" "99:100 2770" "$(stat -c '%u:%g %a' /mnt/disk1/sh/d)"

# started [exit status] [apart]: a run as the shares are, its log in MOVER_LOG and its notices in NOTIFY_LOG; apart: no array
started() {
    rm -rf "$NOTIFY_LOG" /mnt/user0
    [ "${2-}" = apart ] || ln -s disk1 /mnt/user0
    (cd "$T/cwd" && exec bash "$AM" start) >"$T/out" 2>"$T/err"
    check "the run exited ${1:-0}" "${1:-0}" "$?"
    cat "$T/out" >"$MOVER_LOG"
}
# missing <shares>, or none: what a run says of the shares with synchronized files missing, in its log and its notice
missing() {
    local line="Synchronized files missing from $1: if their pool is lost, use Restore in the Mover Tuning settings"
    if [ "$1" = none ]; then
        log_lacks 'synchronized files are missing from'
        check "no notice of it" "" "$(grep -F 'files missing from' "$NOTIFY_LOG")"
    else
        log_count 1 "Warning: synchronized files are missing from $1. If their pool is only not mounted, mount it."
        check "one line of its notice" 1 "$(grep -cF -- "• $line" "$NOTIFY_LOG")"
    fi
}

# synced <case> [key value]...: share sh, its two files synchronized from the pool by a real run, their copies out of the share
synced() {
    lost "$@"
    : >/boot/config/pools/cache.cfg
    mk cache sh/a.txt sh/b.txt
    rm /mnt/user && shown_from cache
    started
    check "both copies are out of the share" "a.txt b.txt" "$(tree "disk1/$OUT/sh" | paste -sd' ')"
}
# pool_lost: the pool's files are gone, and the shares show what disk1 holds
pool_lost() { rm -rf /mnt/cache /mnt/user && shown_from disk1; }

for how in "removed from the server" "not mounted" "made anew and empty"; do
    # shellcheck disable=SC2086
    synced "a run with the pool $how names the share whose synchronized files are missing" $KEEP
    missing none
    pool_lost
    case $how in
    "removed from the server") rm /boot/config/pools/cache.cfg ;;
    "not mounted") unmounted /mnt/cache ;;
    *) mkdir /mnt/cache ;;
    esac
    started
    missing sh
    check "the copies stay" "a.txt b.txt" "$(tree "disk1/$OUT/sh" | paste -sd' ')"
    CASE="$CASE; once they are restored, it says nothing of it"
    restore
    started
    missing none
done

lost "the record is lost with the pool: the share's settings name it"
out_of disk1 sh/a.txt
rm "$SYNC_RECORD"
started
missing sh

# shellcheck disable=SC2086
synced "the pool is made anew, and Synchronize is off since: the share is named" $KEEP
pool_lost
mkdir -p /mnt/cache/sh
sed -i 's/^synchronizeCache=.*/synchronizeCache="no"/' "$CFG"
started
missing sh

# shellcheck disable=SC2086
synced "the pool is made anew, and the share has a folder on another pool too: the share is named" $KEEP rebalanceShares yes
pool_lost
mkdir -p /mnt/cache /mnt/other/sh
: >/boot/config/pools/other.cfg
started
log_has 'Unattended storage: other'
missing sh

# shellcheck disable=SC2086
synced "the pool is lost, and the share is on the array alone since: the share is named" $KEEP
pool_lost
rm /boot/config/pools/cache.cfg
sed -i 's/^shareUseCache=.*/shareUseCache="no"/' /boot/config/shares/sh.cfg
started
missing sh

# the record then holds a line for each: the share's files were synchronized from cache to the array, and from other to other2
for how in "misses files of the first" "misses only a file deleted on the second"; do
    # shellcheck disable=SC2086
    synced "the share changed both its storages, then its first pool is lost: a share that $how" $KEEP removeStaleCopies no
    : >/boot/config/pools/other.cfg
    : >/boot/config/pools/other2.cfg
    mkdir -p /mnt/other2/sh
    mk other sh/c.txt sh/d.txt
    printf '%s\n' 'shareUseCache="yes"' 'shareCachePool="other"' 'shareCachePool2="other2"' >/boot/config/shares/sh.cfg
    started
    check "both have a line" "other|other2/sh cache|user0/sh" \
        "$(sed -nE 's#^([^|]*)\|[^|]*\|[^|]*\|([^/]*/[^/]*)$#\1|\2#p' "$SYNC_RECORD" | sort -t'|' -k2 | paste -sd' ')"
    check "the copies on the second" "c.txt d.txt" "$(tree "other2/$OUT/sh" | paste -sd' ')"
    pool_lost
    rm /boot/config/pools/cache.cfg /mnt/other/sh/c.txt
    mk disk1 sh/d.txt
    if [ "$how" = "misses files of the first" ]; then started && missing sh; else
        mk disk1 sh/a.txt sh/b.txt
        started
        missing none
    fi
done

for how in "both files" "both files and their folder"; do
    # shellcheck disable=SC2086
    synced "$how are deleted on a pool that is there: they are not called missing" $KEEP
    if [ "$how" = "both files" ]; then rm /mnt/cache/sh/{a,b}.txt; else rm -r /mnt/cache/sh; fi
    started
    missing none
done

# shellcheck disable=SC2086
lost "a run with a new pool that has another file of the share puts the synchronized files back itself, and calls none missing" $KEEP
out_of disk1 sh/a.txt
: >/boot/config/pools/cache.cfg
mk cache sh/new.txt
started
missing none
content_is /mnt/disk1/sh/a.txt sh/a.txt

# shellcheck disable=SC2086
lost "two shares miss files: one line names both, and not the one whose files the shares show" $KEEP
for name in a\ b shown; do cp /boot/config/shares/sh.cfg "/boot/config/shares/$name.cfg" && mkdir -p "/mnt/disk1/$name"; done
out_of disk1 "a b/a.txt" sh/a.txt shown/a.txt
mk disk1 shown/a.txt
started
missing "a b, sh"

lost "a server whose one pool is gone does not start a run, and names the share"
out_of disk1 sh/a.txt
printf '%s\n' 'shareCacheEnabled="no"' >/boot/config/share.cfg
started 4
missing sh

lost "a share with copies on two disks is named once"
out_of disk1 sh/a.txt
out_of disk2 sh/b.txt
printf '%s\n' 'shareCacheEnabled="no"' >/boot/config/share.cfg
started 4
missing sh

lost "the part of a copy that a killed run left is not a missing file"
mkdir -p "/mnt/disk1/$OUT/sh" && echo part >"/mnt/disk1/$OUT/sh/.ca.mover.tuning.copies"
started
missing none

lost "a server without an array and with one of its two pools gone does not start a run, and names the share"
: >/boot/config/pools/other.cfg
out_of other sh/a.txt
rm /mnt/user && shown_from other
unmounted /mnt/user0
started 5 apart
missing sh

# shellcheck disable=SC2086
lost "the array's shares are not mounted: no file is called missing" $KEEP
out_of disk1 sh/a.txt
unmounted /mnt/user
started
missing none

NAME="a file deleted on a pool that is there is not called missing"
# shellcheck disable=SC2086
back $KEEP
started
rm /mnt/user && ln -s cache /mnt/user
rm /mnt/cache/sh/a.txt
started
missing none

# the page's Restore button: the real endpoint, with the plugin at Unraid's path
PHP=${MT_PHP:-$(command -v php)}
INSTALLED=/usr/local/emhttp/plugins/ca.mover.tuning
trap 'rm -rf "$INSTALLED"' EXIT
rm -rf "$INSTALLED" && mkdir -p "${INSTALLED%/*}" && ln -s "$(cd "$PLUGIN" && pwd)" "$INSTALLED" || exit 2
# pressed <request method> <answer>: its text, then its status; then the run it started, if any, ends
pressed() {
    # shellcheck disable=SC2016 # php expands its own variables
    check "a $1 is answered with $2" "$2" "$(METHOD=$1 FILE=$INSTALLED/restoreCopies.php "$PHP" -r '$_SERVER["REQUEST_METHOD"] = getenv("METHOD");
        register_shutdown_function(function () { echo http_response_code() ?: 200; }); require getenv("FILE");' 2>&1)"
    local i
    for ((i = 0; i < 100; i++)); do
        ! pgrep -f 'age_mover restorecopies' >/dev/null || { sleep 0.1; continue; }
        break
    done
}
lost "the Restore button puts a missing file back"
out_of disk1 sh/a.txt
pressed POST started200
content_is /mnt/disk1/sh/a.txt sh/a.txt
sent "$(notice_text normal '1 synchronized files put back into their shares.')"
check "the mover log names it" 1 "$(cat "$T"/logs/ca.mover.tuning/Mover_tuning_*.log 2>/dev/null | grep -cF 'Put back "/mnt/disk1/sh/a.txt"')"

lost "a link to it does nothing"
out_of disk1 sh/a.txt
pressed GET 405
check "the file stays missing" no "$([ -e /mnt/disk1/sh/a.txt ] && echo yes || echo no)"

lost "while a move runs, the button starts nothing"
out_of disk1 sh/a.txt
bg /usr/local/sbin/mover sleep 30
echo $! >/var/run/mover.pid
pressed POST 409
check "the file stays missing" no "$([ -e /mnt/disk1/sh/a.txt ] && echo yes || echo no)"
sent ""
kill $! && wait $! 2>/dev/null
rm -f /var/run/mover.pid

rm -rf "${ROOTS[@]}" /mnt/user /boot/config /boot/ca.mover.tuning /var/local/emhttp /usr/local/emhttp/state /etc/unraid-version \
    "${SYNC_RECORD%/*}"
finish
