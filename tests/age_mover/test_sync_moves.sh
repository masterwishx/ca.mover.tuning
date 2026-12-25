#!/bin/bash
# Moves of a cache:yes share's files off its pool when a copy may already be on the array, and what a run that leaves a file
# keeps in the sync record and settings, through the real share loop, holds, planner and moves over several runs, with
# lib.sh's stand-in for Unraid's move (which skips a target that exists).
. "$(dirname "$0")/lib.sh"
ident_cfg

yes='shareUseCache="yes"\nshareCachePool="cache"'
# every file of the pool due to move; kept, by a threshold the pool never reaches
MOVE=(movingThreshold 0 freeingThreshold 0)
KEEP=(movingThreshold 100 freeingThreshold 0)
OLD=2025-06-01
mv_a="move from primary|/mnt/cache|/mnt/user0|sh/a.txt"
sync_a="sync from primary|/mnt/cache|/mnt/user0|sh/a.txt"
sync_n="sync from primary|/mnt/cache|/mnt/user0|sh/n.txt"

# again [key value]...: the next run on the same config file, which keeps the lastCacheSync the last run set
# shellcheck disable=SC1091,SC2034 # globals.sh is written at run time; age_mover's functions read these settings
again() {
    . "$T/globals.sh"
    IS_CRON=1
    while [ $# -ge 2 ]; do cfg_set "$T/cfg" "$1" "$2"; shift 2; done
    getMoverSettings "$T/cfg" >/dev/null 2>"$T/setting.err" || { echo "again: getMoverSettings failed on $T/cfg" >&2; exit 2; }
    MOVER_PROGRESS=yes SYNC_RECORD_OK=yes
}
# first <case> [key value]...: begin, with the record usable as start() finds it
# shellcheck disable=SC2034 # read by the planner and processTheMoves
first() { begin "$@" && SYNC_RECORD_OK=yes; }
# old_file <share/path> <line>: a file on the pool with that line, dated before every case's lastCacheSync
old_file() { mk cache "$1" && printf '%s\n' "$2" >"/mnt/cache/$1" && touch -d "$OLD" "/mnt/cache/$1"; }
# record_line <share/path>: its line in the sync record
record_line() { awk -F'|' -v k="user0/$1" '$4 == k' "$SYNC_RECORD" 2>/dev/null; }
# failing_rsync [all|other]: an rsync that copies nothing and exits 11 for every call but n.txt's, or for every call;
# other: something else takes a.txt's place on the array first
failing_rsync() {
    printf '#!/bin/bash\n[ %q = all ] || case " $* " in *"/sh/n.txt "*) exec %q "$@" ;; esac\n' \
        "${1:-}" "$(PATH=${PATH#"$T/bin:"} command -v rsync)" >"$T/bin/rsync"
    [ "${1:-}" != other ] || printf 'printf "other\\n" >/mnt/user0/sh/a.txt\n' >>"$T/bin/rsync"
    printf 'exit 11\n' >>"$T/bin/rsync"
    chmod 755 "$T/bin/rsync"
    hash -r
}
setting_is() { check "$1 in the config is $2" "$2" "$(cfg_read "$T/cfg" "$1")"; }
# landing_rsync [change]: a move whose copy lands but whose source stays, as rm refuses the pool's names, or with change as
# a.txt there changes after the copy; the case removes the rm stand-in
landing_rsync() {
    if [ "${1:-}" = change ]; then
        after_first_rsync "printf 'more\n' >>/mnt/cache/sh/a.txt && touch -d '5 days ago' /mnt/cache/sh/a.txt"
        return
    fi
    # shellcheck disable=SC2016 # expanded by the stand-in
    standin rm 'case "${@: -1}" in /mnt/cache/*) echo "rm: cannot remove ${@: -1}: Operation not permitted" >&2; exit 1 ;; esac'
}

for edit in no yes; do
    first "Unraid's move: a synchronized file$([ $edit = yes ] && echo ' changed since its sync') leaves the pool, and the array holds the file the share showed" \
        synchronizeCache yes movefilesTool move "${KEEP[@]}"
    old_file sh/a.txt synced
    planned "$yes" "$sync_a"
    array_is sh sh/a.txt
    want=synced
    [ $edit = no ] || { want=changed; printf '%s\n' "$want" >/mnt/cache/sh/a.txt && touch -d "10 days ago" /mnt/cache/sh/a.txt; }
    again "${MOVE[@]}"
    planned "$yes" "$mv_a"
    cache_is sh
    array_is sh sh/a.txt
    content_is /mnt/user0/sh/a.txt "$want"
    log_lacks 'Still on the source'
    counter MOVEDFILES 1
    counter NOTMOVEDFILES 0
    counter SYNCFAILED 0
    keys "the record (no copy left to remove as stale)" "$SYNC_RECORD"
done

first "Unraid's move: a synchronized file of a share whose own settings synchronize, though the global ones do not, leaves the pool" \
    movefilesTool move "${KEEP[@]}"
mkdir -p "$MOVERTUNING_OVERRIDE_CFGFOLDER"
printf '%s\n' 'moverOverride="yes"' 'synchronizeCache="yes"' >"$MOVERTUNING_OVERRIDE_CFGFOLDER/sh.cfg"
old_file sh/a.txt synced
planned "$yes" "$sync_a"
again "${MOVE[@]}"
planned "$yes" "$mv_a"
cache_is sh
content_is /mnt/user0/sh/a.txt synced
log_lacks 'Still on the source'
counter MOVEDFILES 1
rm -rf "$MOVERTUNING_OVERRIDE_CFGFOLDER"

first "test mode, Unraid's move: a synchronized file would move as with the Rsync tool" synchronizeCache yes movefilesTool move \
    "${KEEP[@]}"
old_file sh/a.txt synced
planned "$yes" "$sync_a"
again "${MOVE[@]}" testmode yes
planned "$yes" "$mv_a"
log_has "TEST MODE: Would move as with the Rsync tool, as Unraid's move skips a file already at its place: \"/mnt/cache/./sh/a.txt\""
log_lacks 'TEST MODE: Would stay on the source'
cache_is sh sh/a.txt
counter MOVEDFILES 1
counter NOTMOVEDFILES 0

first "Unraid's move leaves a file of a share that does not synchronize where the array holds another file at its place" \
    movefilesTool move "${MOVE[@]}"
old_file sh/a.txt pool
mk user0 sh/a.txt && printf 'array\n' >/mnt/user0/sh/a.txt
planned "$yes" "$mv_a"
content_is /mnt/cache/sh/a.txt pool
content_is /mnt/user0/sh/a.txt array
log_has 'Still on the source after the move: "/mnt/cache/sh/a.txt" (move: File exists)'
counter MOVEDFILES 0
counter NOTMOVEDFILES 1

for tool in rsync move sync; do
    act=move thresholds=("${MOVE[@]}")
    [ "$tool" != sync ] || act=sync thresholds=("${KEEP[@]}")
    first "$tool: a file whose folder on the array is a link back to its folder on the pool stays, its only copy" \
        movefilesTool "${tool/sync/rsync}" synchronizeCache "$([ "$tool" = sync ] && echo yes || echo no)" "${thresholds[@]}"
    old_file sh/p/a.txt only
    mkdir -p /mnt/user0/sh && ln -s /mnt/cache/sh/p /mnt/user0/sh/p
    planned "$yes" "$act from primary|/mnt/cache|/mnt/user0|sh/p/a.txt"
    content_is /mnt/cache/sh/p/a.txt only
    log_has 'Left in place, as its place under "/mnt/user0/" leads back to the source: "/mnt/cache/./sh/p/a.txt"'
    counter MOVEDFILES 0
    counter NOTMOVEDFILES 1
    [ "$tool" != sync ] || check "nothing is recorded" "" "$(cat "$SYNC_RECORD" "$SYNC_RECORD.changes" 2>/dev/null)"
done

first "Unraid's move, with a sync record it cannot read: a synchronized file whose place on the array holds a link to nowhere leaves the pool" \
    synchronizeCache yes movefilesTool move "${KEEP[@]}"
old_file sh/a.txt synced
planned "$yes" "$sync_a"
rm /mnt/user0/sh/a.txt && ln -s /nowhere /mnt/user0/sh/a.txt
again "${MOVE[@]}"
# a file where the record's folder must be
rm -rf "$T/record" && : >"$T/record"
planned "$yes" "$mv_a"
cache_is sh
content_is /mnt/user0/sh/a.txt synced
counter MOVEDFILES 1

first "a move left on the pool of a share that does not synchronize does not hold the last sync date of one that does" \
    synchronizeCache yes movefilesTool move
mk cache sh/n.txt sh2/b.txt
mk user0 sh2/b.txt
{ row 'sync from primary' f sh/n.txt; row 'move from primary' f sh2/b.txt; } | list
SHARE_SYNC_SETTINGS="yes|0|sh"$'\n'"no|0|sh2"$'\n'
run_moves
log_has 'Still on the source after the move: "/mnt/cache/sh2/b.txt" (move: File exists)'
counter SYNCFAILED 0
log_has "Set last sync date in $T/cfg"

# sh synchronizes, sh2 does not: only a move left on sh's pool holds the last sync date
for share in sh sh2; do
    first "a move left on the pool of $share as in use $([ $share = sh ] && echo holds || echo 'does not hold') the last sync date" \
        synchronizeCache yes
    mk cache sh/n.txt "$share/u.txt"
    { row 'sync from primary' f sh/n.txt; row 'move from primary' f "$share/u.txt"; } | list
    SHARE_SYNC_SETTINGS="yes|0|sh"$'\n'"no|0|sh2"$'\n'
    sleep 60 9<"/mnt/cache/$share/u.txt" &
    holder=$!
    for _ in {1..100}; do [ "$(readlink "/proc/$holder/fd/9" 2>/dev/null)" = "/mnt/cache/$share/u.txt" ] && break; sleep 0.05; done
    run_moves
    kill "$holder"
    wait "$holder" 2>/dev/null
    log_has "In use, left for a later run: \"/mnt/cache/./$share/u.txt\""
    if [ "$share" = sh ]; then
        counter SYNCFAILED 1
        log_lacks 'Set last sync date'
    else
        counter SYNCFAILED 0
        log_has "Set last sync date in $T/cfg"
    fi
done

first "rsync: a file whose place on the array is a link to the file itself leaves the pool for a real copy there" movefilesTool rsync \
    "${MOVE[@]}"
old_file sh/a.txt only
mkdir -p /mnt/user0/sh && ln -s /mnt/cache/sh/a.txt /mnt/user0/sh/a.txt
planned "$yes" "$mv_a"
cache_is sh
content_is /mnt/user0/sh/a.txt only
log_lacks 'Left in place'
counter MOVEDFILES 1

# the mover's own copy, landed while the source stayed, is recorded as sent: the next run moves the file over it
for change in no yes; do
    first "a synchronized file whose move's copy landed but whose source stayed$([ $change = yes ] && echo ', changed after the copy,') moves the next run" \
        synchronizeCache yes "${KEEP[@]}"
    old_file sh/a.txt synced
    planned "$yes" "$sync_a"
    printf 'edited\n' >/mnt/cache/sh/a.txt && touch -d "10 days ago" /mnt/cache/sh/a.txt
    landing_rsync "$([ $change = yes ] && echo change)"
    again "${MOVE[@]}"
    planned "$yes" "$mv_a"
    log_has 'Still on the source after the move: "/mnt/cache/sh/a.txt"'
    content_is /mnt/user0/sh/a.txt edited
    check "the record line of a.txt is the landed copy's" "$(stat -c '%s|%Y' /mnt/user0/sh/a.txt)" \
        "$(record_line sh/a.txt | cut -d'|' -f1,2 | sed 's/\.[0-9]*$//')"
    rm -f "$T/bin/rsync" "$T/bin/rm" && hash -r
    again "${MOVE[@]}"
    planned "$yes" "$mv_a"
    log_lacks 'Not moved: something else'
    cache_is sh
    if [ $change = yes ]; then content_is /mnt/user0/sh/a.txt edited more; else content_is /mnt/user0/sh/a.txt edited; fi
    counter MOVECONFLICTFILES 0
    counter MOVEDFILES 1
done

# the move refreshes the synchronized copy as the file gains a name on the pool: both names stay there, and the copy, which
# was there before, stays recorded as sent; the next run moves the file over it
first "a synchronized file that gained a name during its move stays on the pool, its refreshed copy recorded" \
    synchronizeCache yes "${KEEP[@]}"
old_file sh/a.txt synced
planned "$yes" "$sync_a"
printf 'edited\n' >/mnt/cache/sh/a.txt && touch -d "10 days ago" /mnt/cache/sh/a.txt
standin rsync '[ -e /mnt/cache/sh/c.txt ] || ln /mnt/cache/sh/a.txt /mnt/cache/sh/c.txt'
again "${MOVE[@]}"
planned "$yes" "$mv_a"
cache_is sh sh/a.txt sh/c.txt
content_is /mnt/user0/sh/a.txt edited
counter LINKEDFILES 1
counter SYNCFAILED 1
log_has "Gained a name outside this run's plan during its move (2 names, 1 planned), left for a later run: \"/mnt/cache/./sh/a.txt\""
check "the record line of a.txt is the refreshed copy's" "$(stat -c '%s|%Y' /mnt/user0/sh/a.txt)" \
    "$(record_line sh/a.txt | cut -d'|' -f1,2 | sed 's/\.[0-9]*$//')"
rm -f "$T/bin/rsync" && hash -r
again "${MOVE[@]}"
planned "$yes" "$mv_a"$'\n'"move from primary|/mnt/cache|/mnt/user0|sh/c.txt"
cache_is sh
links 2 sh/c.txt
log_lacks 'Not moved: something else'

# a move that fails leaves an unchanged file on the pool: its record line comes back while its copy is still the synced one,
# so later runs keep the file as synchronized; the run holds lastCacheSync, though n.txt synced
first "a synchronized file the move leaves on the pool keeps its record line while its copy is still the synced one" \
    synchronizeCache yes "${KEEP[@]}"
old_file sh/a.txt synced
planned "$yes" "$sync_a"
line=$(record_line sh/a.txt)
mk cache sh/n.txt
failing_rsync
again "${MOVE[@]}" age yes daysold 5
planned "$yes" "$mv_a"$'\n'"$sync_n"
content_is /mnt/cache/sh/a.txt synced
log_has 'Still on the source after the move: "/mnt/cache/sh/a.txt"'
counter SYNCFAILED 1
log_lacks 'Set last sync date'
log_has 'Last sync date not set: this run left a file or a share out (see above).'
check "the record line of a.txt is the one its sync wrote" "$line" "$(record_line sh/a.txt)"
rm -f "$T/bin/rsync" && hash -r
again "${KEEP[@]}" age no
planned "$yes" "keep on primary|/mnt/cache|none|sh/a.txt"$'\n'"$sync_n"
content_is /mnt/user0/sh/a.txt synced
log_lacks 'Not synchronized'

# each name a failed move leaves looks its copy up in the record: the run reads the record once, as a spy on the real
# syncRecordIndex counts
first "moves that leave several synchronized files on the pool read the sync record once" synchronizeCache yes "${KEEP[@]}"
old_file sh/a.txt synced
# a day newer, so the Move order (oldest first) puts it second
old_file sh/b.txt synced && touch -d 2025-06-02 /mnt/cache/sh/b.txt
planned "$yes" "$sync_a"$'\n'"sync from primary|/mnt/cache|/mnt/user0|sh/b.txt"
failing_rsync
rm -f "$T/indexed"
eval "real_$(declare -f syncRecordIndex)"
syncRecordIndex() { echo read >>"$T/indexed"; real_syncRecordIndex; }
again "${MOVE[@]}"
planned "$yes" "$mv_a"$'\n'"move from primary|/mnt/cache|/mnt/user0|sh/b.txt"
eval "$(declare -f real_syncRecordIndex | sed '1s/^real_//')"
rm -f "$T/bin/rsync" && hash -r
log_has 'Still on the source after the move: "/mnt/cache/sh/b.txt"'
keys "the record" "$SYNC_RECORD" user0/sh/a.txt user0/sh/b.txt
check "the times the run read the sync record" 1 "$(wc -l <"$T/indexed" 2>&1)"

conflict="Not moved: something else is already at \"/mnt/user0/sh/a.txt\", not its synchronized copy; move it aside to move \"/mnt/cache/sh/a.txt\""
# moved_aside_not <what>: the move of a.txt left both files and said so; the run's sync date is not held for it
moved_aside_not() {
    content_is /mnt/cache/sh/a.txt synced
    content_is /mnt/user0/sh/a.txt "$@"
    log_has "$conflict"
    : >"$NOTIFY_LOG"
    # Errors only passes a failure alone
    NOTIFY=errorsOnly ELAPSED_TIME=' 1 sec' reportTotals >/dev/null
    check "the notice, which Errors only sends" 1 "$(grep -cxF '>• 1 files not moved: something else is in their place on Secondary' "$NOTIFY_LOG")"
    log_has '1 files were not moved: something else is already in their place or on their way on the secondary storage. If Mover Tuning logs its actions, its log shows what is in the way, for up to 100 names a run.'
    counter MOVECONFLICTFILES 1
    counter NOTMOVEDFILES 0
    counter SYNCFAILED 0
}

# what took the copy's place during a move that failed is not the file as sent: unrecorded, so the next run leaves both files
first "a file that took a synchronized file's place on the array while its move failed is kept the next run" \
    synchronizeCache yes "${KEEP[@]}"
old_file sh/a.txt synced
planned "$yes" "$sync_a"
failing_rsync other
again "${MOVE[@]}"
planned "$yes" "$mv_a"
log_has 'Still on the source after the move: "/mnt/cache/sh/a.txt"'
check "the record line of a.txt" "" "$(record_line sh/a.txt)"
rm -f "$T/bin/rsync" && hash -r
again "${MOVE[@]}"
planned "$yes" "$mv_a"
moved_aside_not other

for tool in rsync move; do
    first "$tool: a move of a synchronized file whose copy was changed by hand leaves both files" synchronizeCache yes \
        movefilesTool "$tool" "${KEEP[@]}"
    old_file sh/a.txt synced
    planned "$yes" "$sync_a"
    printf 'by hand\n' >>/mnt/user0/sh/a.txt
    again "${MOVE[@]}"
    planned "$yes" "$mv_a"
    moved_aside_not synced "by hand"
    # the record no longer names a copy there: kept on the pool, the file is copied once that one is moved aside
    keys "the record" "$SYNC_RECORD"
    mv /mnt/user0/sh/a.txt /mnt/user0/sh/a.txt.aside
    again "${KEEP[@]}"
    planned "$yes" "sync unrecorded from primary|/mnt/cache|/mnt/user0|sh/a.txt"
    content_is /mnt/user0/sh/a.txt synced

    first "$tool: a move of a file whose sync left something else in its place leaves both files" synchronizeCache yes \
        movefilesTool "$tool" "${KEEP[@]}"
    again lastCacheSync 1767323045
    old_file sh/a.txt synced
    mk user0 sh/a.txt && printf 'array\n' >/mnt/user0/sh/a.txt
    planned "$yes" "sync unrecorded from primary|/mnt/cache|/mnt/user0|sh/a.txt"
    log_has 'Not synchronized: something else is already at "/mnt/user0/sh/a.txt"; move it aside to synchronize "/mnt/cache/sh/a.txt"'
    # a copy left for the user to move aside does not keep Resynchronize on Run once
    counter NOTSYNCED 0
    again "${MOVE[@]}"
    planned "$yes" "$mv_a"
    moved_aside_not array
done

first "test mode: a move of a synchronized file whose copy was changed by hand leaves the record as it is" synchronizeCache yes \
    "${KEEP[@]}"
old_file sh/a.txt synced
planned "$yes" "$sync_a"
printf 'by hand\n' >>/mnt/user0/sh/a.txt
again "${MOVE[@]}" testmode yes
planned "$yes" "$mv_a"
log_has "$conflict"
keys "the record" "$SYNC_RECORD" user0/sh/a.txt
check "the record's changes" "" "$(cat "$SYNC_RECORD.changes" 2>/dev/null)"

# a key from another folder of the share, as when another pool replaced its primary, goes at the run's start when the file
# there is not the copy's: the move then finds something else at the file's place, in Test Mode too
for mode in no yes; do
    first "$([ $mode = yes ] && echo 'test mode: ')a move whose copy was synchronized from another folder of the share, not from the file now there, leaves the file" \
        synchronizeCache yes "${KEEP[@]}"
    old_file sh/a.txt synced
    planned "$yes" "$sync_a"
    sed -i 's#^cache\(|[^|]*||user0/sh\)$#other\1#' "$SYNC_RECORD"
    check "the share's line names the other pool" 1 "$(grep -c '^other|[^|]*||user0/sh$' "$SYNC_RECORD")"
    printf 'replaced\n' >>/mnt/cache/sh/a.txt && touch -d "$OLD" /mnt/cache/sh/a.txt
    again "${MOVE[@]}" testmode $mode
    planned "$yes" "$mv_a"
    log_has "$conflict"
    content_is /mnt/user0/sh/a.txt synced
    cache_is sh sh/a.txt
done

# group <first share> <second share>: sh/h/a.txt and sh2/k/b.txt, one file, with their rows in that order; sh synchronizes,
# sh2 does not
group() {
    mk cache sh/h/a.txt
    mkdir -p /mnt/cache/sh2/k && ln /mnt/cache/sh/h/a.txt /mnt/cache/sh2/k/b.txt
    local -A at=([sh]=sh/h/a.txt [sh2]=sh2/k/b.txt)
    { row 'move from primary' f "${at[$1]}"; row 'move from primary' f "${at[$2]}"; } | list
    SHARE_SYNC_SETTINGS="yes|0|sh"$'\n'"no|0|sh2"$'\n'
    # the record and its folder, as the planner leaves them
    syncRecordLoad >/dev/null
}

for tool in rsync move; do
    first "$tool: a hardlink group led by a name in a share that does not synchronize stays when something else is at the place of its name in one that does" \
        movefilesTool "$tool"
    group sh2 sh
    mk user0 sh/h/a.txt && printf 'by hand\n' >/mnt/user0/sh/h/a.txt
    run_moves
    log_has 'Not moved: something else is already at "/mnt/user0/sh/h/a.txt", not its synchronized copy; move it aside to move "/mnt/cache/sh/h/a.txt"'
    cache_is sh sh/h sh/h/a.txt sh2 sh2/k sh2/k/b.txt
    content_is /mnt/user0/sh/h/a.txt "by hand"
    counter MOVECONFLICTFILES 2
    counter MOVEDFILES 0
done

first "rsync: a hardlink group led by a name in a share that synchronizes replaces what is at the place of its name in one that does not" \
    movefilesTool rsync
group sh sh2
mk user0 sh2/k/b.txt && printf 'other\n' >/mnt/user0/sh2/k/b.txt
run_moves
log_lacks 'Not moved'
cache_is sh sh/h sh2 sh2/k
content_is /mnt/user0/sh2/k/b.txt x
links 2 sh2/k/b.txt
counter MOVEDFILES 2

first "a hardlink group led by a name in a share that does not synchronize, whose copies landed but whose sources stayed, holds the last sync date and records the copy of its name in one that does" \
    movefilesTool rsync
group sh2 sh
landing_rsync
run_moves
rm -f "$T/bin/rsync" "$T/bin/rm" && hash -r
log_has 'Still on the source after the move: "/mnt/cache/sh/h/a.txt"'
counter SYNCFAILED 1
check "the record line of sh/h/a.txt is the landed copy's" "$(stat -c '%s|%Y' /mnt/user0/sh/h/a.txt)" \
    "$(record_line sh/h/a.txt | cut -d'|' -f1,2 | sed 's/\.[0-9]*$//')"
check "the record line of sh2/k/b.txt" "" "$(record_line sh2/k/b.txt)"

first "a move left for something else at its place, whose record line cannot be dropped, removes the record" movefilesTool rsync
mk cache sh/a.txt
mk user0 sh/a.txt && printf 'by hand\n' >/mnt/user0/sh/a.txt
row 'move from primary' f sh/a.txt | list
# shellcheck disable=SC2034 # read by processTheMoves
SHARE_SYNC_SETTINGS="yes|0|sh"$'\n'
syncRecordLoad >/dev/null
printf '%s\n' '2|1.0|1.0|user0/sh/a.txt' >"$SYNC_RECORD"
# a link to nowhere where the changes file goes
ln -s "$T/nowhere/changes" "$SYNC_RECORD.changes"
run_moves
log_has 'Not moved: something else is already at "/mnt/user0/sh/a.txt", not its synchronized copy; move it aside to move "/mnt/cache/sh/a.txt"'
log_has "Warning: the sync record \"$SYNC_RECORD\" cannot note this run's moves: it is removed, and the next run starts as after a restart"
check "no record" no "$([ -e "$SYNC_RECORD" ] && echo yes || echo no)"
content_is /mnt/user0/sh/a.txt "by hand"
counter MOVECONFLICTFILES 1

first "with a sync record it cannot read, a move replaces what is in its place, as it cannot tell its copy" synchronizeCache yes \
    "${KEEP[@]}"
old_file sh/a.txt synced
planned "$yes" "$sync_a"
printf 'by hand\n' >>/mnt/user0/sh/a.txt
again "${MOVE[@]}"
rm -rf "$T/record" && : >"$T/record"
planned "$yes" "$mv_a"
plan_log_has 'Warning: cannot read or update the sync record'

cache_is sh
content_is /mnt/user0/sh/a.txt synced
counter MOVECONFLICTFILES 0

# the array's copy is then the only one: no run may replace it, nor delete it as a synchronized copy once the link is gone too
to_link() { rm "/mnt/cache/$1" && ln -s "/mnt/user0/$1" "/mnt/cache/$1"; }
for tool in rsync move; do for how in synchronized moved; do
    first "a link that took the place of a synchronized file is not $how over the copy it leads to ($tool)" synchronizeCache yes \
        movefilesTool $tool "${KEEP[@]}"
    old_file sh/a.txt synced
    planned "$yes" "$sync_a"
    to_link sh/a.txt
    if [ $how = moved ]; then
        again "${MOVE[@]}"
        planned "$yes" "$mv_a"
        counter MOVECONFLICTFILES 1
    else
        again
        planned "$yes" "$sync_a"
        counter SYNCCONFLICTFILES 1
    fi
    content_is /mnt/user0/sh/a.txt synced
    check "the link" /mnt/user0/sh/a.txt "$(readlink /mnt/cache/sh/a.txt)"
    check "the record line" "" "$(record_line sh/a.txt)"
done; done

first "the copy such a link leads to stays when the link is deleted" synchronizeCache yes "${KEEP[@]}"
old_file sh/a.txt synced && old_file sh/n.txt n
# a day newer, so the planner's order (oldest first) puts it second
touch -d 2025-06-02 /mnt/cache/sh/n.txt
planned "$yes" "$sync_a"$'\n'"$sync_n"
to_link sh/a.txt
again
planned "$yes" "keep on primary|/mnt/cache|none|sh/n.txt"$'\n'"$sync_a"
rm /mnt/cache/sh/a.txt
again
planned "$yes" "keep on primary|/mnt/cache|none|sh/n.txt"
content_is /mnt/user0/sh/a.txt synced
counter STALEREMOVED 0

first "a link on a pool its share does not use leaves the record line of the copy it does not replace" synchronizeCache yes rebalanceShares yes \
    "${KEEP[@]}"
old_file sh/a.txt synced
planned "$yes" "$sync_a"
line=$(record_line sh/a.txt)
mkdir -p /mnt/other/sh && ln -s /mnt/user0/sh/a.txt /mnt/other/sh/a.txt
again
planned "$yes" "keep on primary|/mnt/cache|none|sh/a.txt
move unattended to secondary|/mnt/other|/mnt/user0|sh/a.txt"
content_is /mnt/user0/sh/a.txt synced
check "the record line" "$line" "$(record_line sh/a.txt)"
counter MOVECONFLICTFILES 1

first "a link left for the file at its place writes nothing in a record's folder the mover does not trust" synchronizeCache yes "${KEEP[@]}"
old_file sh/a.txt synced
planned "$yes" "$sync_a"
to_link sh/a.txt
again "${MOVE[@]}"
chmod 777 "$T/record"
planned "$yes" "$mv_a"
plan_log_has 'Warning: cannot read or update the sync record'
content_is /mnt/user0/sh/a.txt synced
counter MOVECONFLICTFILES 1
check "a change noted for the record" no "$([ -e "$SYNC_RECORD.changes" ] && echo yes || echo no)"

first "a run that leaves a file unsynchronized keeps Resynchronize on Run once; Rebalance goes back as before" \
    synchronizeCache yes resynchronizeCache run-once rebalanceShares run-once "${KEEP[@]}"
old_file sh/a.txt synced
failing_rsync all
planned "$yes" "$sync_a"
counter NOTSYNCED 1
resetRunOnceMoverSettings >/dev/null 2>>"$T/setting.err"
setting_is resynchronizeCache run-once
setting_is rebalanceShares no
log_has "Left resynchronizeCache on 'run-once' in $T/cfg: a copy failed in this run, so it runs once more"
log_has "Reset rebalanceShares from 'run-once' to 'no' in $T/cfg"
check "the run noted the config it kept" "$T/cfg" "$(cat "$RESYNC_KEPT" 2>&1)"
again
planned "$yes" "$sync_a"
resetRunOnceMoverSettings >/dev/null 2>>"$T/setting.err"
setting_is resynchronizeCache no
log_has "A copy failed again: resynchronizeCache in $T/cfg is not kept on 'run-once' a second time; the log names the files"
log_has "Reset resynchronizeCache from 'run-once' to 'no' in $T/cfg"
gone "$RESYNC_KEPT"

first "a run kept for one more after a failed copy, whose copies then succeed, resets Resynchronize" synchronizeCache yes \
    resynchronizeCache run-once "${KEEP[@]}"
old_file sh/a.txt synced
failing_rsync all
planned "$yes" "$sync_a"
resetRunOnceMoverSettings >/dev/null 2>>"$T/setting.err"
setting_is resynchronizeCache run-once
rm -f "$T/bin/rsync" && hash -r
again
planned "$yes" "$sync_a"
counter NOTSYNCED 0
resetRunOnceMoverSettings >/dev/null 2>>"$T/setting.err"
setting_is resynchronizeCache no
log_has "Reset resynchronizeCache from 'run-once' to 'no' in $T/cfg"
log_lacks 'failed again'
gone "$RESYNC_KEPT"

first "a failed copy resets Resynchronize at once when the run cannot note that it kept it" synchronizeCache yes \
    resynchronizeCache run-once "${KEEP[@]}"
old_file sh/a.txt synced
failing_rsync all
planned "$yes" "$sync_a"
RESYNC_KEPT=$T/none/resync.kept resetRunOnceMoverSettings >/dev/null 2>>"$T/setting.err"
setting_is resynchronizeCache no
log_has "A copy failed, but resynchronizeCache in $T/cfg cannot be kept on 'run-once' for one more run: \"$T/none/resync.kept.new\" cannot be written"
log_has "Reset resynchronizeCache from 'run-once' to 'no' in $T/cfg"

first "a Resynchronize set to Yes during a run whose copy failed stays Yes, and the run notes nothing" synchronizeCache yes \
    resynchronizeCache run-once "${KEEP[@]}"
old_file sh/a.txt synced
failing_rsync all
planned "$yes" "$sync_a"
counter NOTSYNCED 1
cfg_set "$T/cfg" resynchronizeCache yes
resetRunOnceMoverSettings >/dev/null 2>>"$T/setting.err"
setting_is resynchronizeCache yes
log_lacks "Left resynchronizeCache"
gone "$RESYNC_KEPT"

first "a run whose only failure is a move from primary resets Resynchronize from Run once" \
    synchronizeCache yes resynchronizeCache run-once "${MOVE[@]}"
old_file sh/a.txt synced
failing_rsync
planned "$yes" "$mv_a"
counter SYNCFAILED 1
counter NOTSYNCED 0
resetRunOnceMoverSettings >/dev/null 2>>"$T/setting.err"
setting_is resynchronizeCache no
log_has "Reset resynchronizeCache from 'run-once' to 'no' in $T/cfg"

first "a run whose sync copied the file, though rsync reported an error, resets Resynchronize from Run once" \
    synchronizeCache yes resynchronizeCache run-once "${KEEP[@]}"
old_file sh/a.txt synced
printf '#!/bin/bash\n%q "$@"\nexit 23\n' "$(PATH=${PATH#"$T/bin:"} command -v rsync)" >"$T/bin/rsync" && chmod 755 "$T/bin/rsync" && hash -r
planned "$yes" "$sync_a"
content_is /mnt/user0/sh/a.txt synced
counter SYNCFAILED 1
counter NOTSYNCED 0
resetRunOnceMoverSettings >/dev/null 2>>"$T/setting.err"
setting_is resynchronizeCache no

first "a file to synchronize that became a folder before its turn copies neither the folder nor its files" synchronizeCache yes
mk cache sh/a.txt
row 'sync from primary' f sh/a.txt | list
rm /mnt/cache/sh/a.txt && mk cache sh/a.txt/in.txt
run_moves
holds user0
cache_is sh sh/a.txt sh/a.txt/in.txt
log_has 'Did not arrive: "/mnt/cache/sh/a.txt"'
counter NOTSYNCED 1

# movesynced, the run before the Unraid move (with_scripts): every file of the cache:yes shares that synchronize moves,
# whatever the thresholds and filters; nothing syncs or rebalances
first "the run before the Unraid move: a.txt moves whatever the thresholds and filters, and n.txt, in use, stays and is not synchronized" \
    synchronizeCache yes "${KEEP[@]}" sizefSync yes sizeinMSync 1 filetypesf yes filetypesv .txt
old_file sh/a.txt a
mk cache sh/n.txt
sleep 60 9<"/mnt/cache/sh/n.txt" &
holder=$!
for _ in {1..100}; do [ "$(readlink "/proc/$holder/fd/9" 2>/dev/null)" = /mnt/cache/sh/n.txt ] && break; sleep 0.05; done
SYNCED_PASS=yes planned "$yes" "$mv_a"$'\n'"keep on primary|/mnt/cache|none|sh/n.txt"
kill "$holder"
wait "$holder" 2>/dev/null
cache_is sh sh/n.txt
array_is sh sh/a.txt
plan_log_has "Mover action: cache->user0 (cache:yes), before Unraid's move, which leaves a file whose copy is already on user0"
plan_log_lacks 'Sync Size: only files smaller than'
log_lacks 'Set last sync date'

mkdir -p "$T/shares"
for only in "" sh; do
    first "the run before the Unraid move moves the files of the cache:yes shares that synchronize${only:+, those of $only alone for its share Move}, never those of a cache:prefer share or of one with no valid mode, and names neither in a notice" \
        synchronizeCache yes "${KEEP[@]}"
    printf '%b\n' "$yes" >"$T/shares/sh2.cfg"
    printf '%b\n' 'shareUseCache="prefer"\nshareCachePool="cache"' >"$T/shares/pr.cfg"
    : >"$T/shares/bad.cfg"
    old_file sh/a.txt a
    mk cache sh2/b.txt bad/d.txt
    mk disk1 pr/c.txt
    rows=$mv_a
    [ -n "$only" ] || rows+=$'\n'"move from primary|/mnt/cache|/mnt/user0|sh2/b.txt"
    MOVER_SHARE=$only SYNCED_PASS=yes planned "$yes" "$rows"
    if [ -n "$only" ]; then
        plan_log_has "=> Skipping: before Unraid's move, Mover Tuning moves only the share sh, if it is a cache:yes share that synchronizes"
        cache_is bad bad/d.txt sh sh2 sh2/b.txt
        array_is sh sh/a.txt
    else
        cache_is bad bad/d.txt sh sh2
        array_is sh sh/a.txt sh2 sh2/b.txt
    fi
    holds disk1 pr pr/c.txt
    notices ""
    rm -f "$T/shares/sh2.cfg" "$T/shares/pr.cfg" "$T/shares/bad.cfg"
done

first "the run before the Unraid move rebalances nothing" synchronizeCache yes rebalanceShares yes "${KEEP[@]}"
old_file sh/a.txt a
mk other sh/u.txt
SYNCED_PASS=yes planned "$yes" "$mv_a"
holds other sh sh/u.txt
array_is sh sh/a.txt

finish
