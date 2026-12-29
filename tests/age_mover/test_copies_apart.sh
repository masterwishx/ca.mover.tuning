#!/bin/bash
# shellcheck disable=SC2034 # the settings set here are read by age_mover's functions, sourced from funcs.sh
# The synchronized copies of a share that is a file system of its own on their disk, as a ZFS dataset is: no rename takes one
# out of the share, so each goes as a checked copy. A tmpfs mounted at /mnt/disk1/sh makes the stand-ins of apart needless.
. "$(dirname "$0")/lib.sh"
. "$(dirname "$0")/record_lib.sh"
. "$(dirname "$0")/copies_lib.sh"
STAYS='stays in the share, which shows it once its file is deleted, moved or renamed'

out "a synchronized file's copy goes out of a share that is its own file system, whole, and its removal later finds it"
mk cache sh/d/a.txt sh/keep.txt
chmod 640 /mnt/cache/sh/d/a.txt && chown 99:100 /mnt/cache/sh/d/a.txt && setfattr -n user.note -v kept /mnt/cache/sh/d/a.txt
old sh/d/a.txt sh/keep.txt
touch -d @1500000000 /mnt/cache/sh/d
apart
plan sh/d/a.txt sh/keep.txt
run_moves
share_is d
copies_are sh sh/d sh/d/a.txt sh/keep.txt
no_part
a=/mnt/disk1/$OUT/sh/d/a.txt
content_is "$a" x
check "the copy keeps its file's mode, owner, date and size" "$(stat -c '%a %u:%g %.9Y %s' /mnt/cache/sh/d/a.txt)" "$(stat -c '%a %u:%g %.9Y %s' "$a")"
check "the copy keeps its file's attribute" kept "$(getfattr --only-values -n user.note "$a" 2>/dev/null)"
check "the folder on the array has its file's folder's date" 1500000000 "$(stat -c %Y /mnt/user0/sh/d)"
recorded user0/sh/d/a.txt user0/sh/keep.txt
counter MOVEDFILES 2
log_lacks Warning
plan sh/d/a.txt sh/keep.txt
actions $'keep on primary: sh/d/a.txt\nkeep on primary: sh/keep.txt'
rm /mnt/cache/sh/d/a.txt
: | list
prune
copies_are sh sh/keep.txt
recorded user0/sh/keep.txt
counter STALEREMOVED 1

out "a file changed since its sync gets a new copy out of the share, and no older one stays on any disk"
copied sh/d/a.txt
mkdir -p "/mnt/disk2/$OUT/sh/d" && printf 'older\n' >"/mnt/disk2/$OUT/sh/d/a.txt"
printf 'newer\n' >/mnt/cache/sh/d/a.txt
apart
standin cp "echo \"\$*\" >>'$T/cps'"
row 'sync from primary' f sh/d/a.txt | list
SYNC_RECORD_OK=yes
run_moves
share_is d
copies_are sh sh/d sh/d/a.txt
content_is "/mnt/disk1/$OUT/sh/d/a.txt" newer
gone "/mnt/disk2/$OUT/sh/d/a.txt"
no_part
recorded user0/sh/d/a.txt
counter MOVEDFILES 1
check "one copy out, none back into the share" 1 "$(wc -l <"$T/cps" | tr -d ' ')"
rm -f "$T/cps"

for tool in rsync move; do
    out "a due file moves into a share that is its own file system, and its copy goes: tool $tool" movefilesTool $tool
    copied sh/d/a.txt
    printf 'newer\n' >/mnt/cache/sh/d/a.txt
    apart
    row 'move from primary' f sh/d/a.txt | list
    SYNC_RECORD_OK=yes
    run_moves
    share_is d d/a.txt
    content_is /mnt/user0/sh/d/a.txt newer
    gone /mnt/cache/sh/d/a.txt
    gone "/mnt/disk1/$OUT/sh/d/a.txt"
    counter NOTMOVEDFILES 0
done

out "a due file that does not move keeps its copy out of the share, and the record its line"
copied sh/a.txt
apart
standin rsync 'exit 23'
row 'move from primary' f sh/a.txt | list
SYNC_RECORD_OK=yes
run_moves
there /mnt/cache/sh/a.txt
share_is
copies_are sh sh/a.txt
recorded user0/sh/a.txt
counter NOTMOVEDFILES 1

out "a due file that gains a name as it moves keeps the record line of its copy, whose removal later finds it"
copied sh/a.txt sh/keep.txt
apart
after_first_rsync 'ln /mnt/cache/sh/a.txt /mnt/cache/sh/b.txt'
row 'move from primary' f sh/a.txt | list
SYNC_RECORD_OK=yes
run_moves
there /mnt/cache/sh/a.txt
share_is
recorded user0/sh/a.txt user0/sh/keep.txt
rm /mnt/cache/sh/a.txt /mnt/cache/sh/b.txt
: | list
prune
copies_are sh sh/keep.txt
together

for was in none older; do
    out "a file deleted as it is synchronized does not show again, and no copy of it is left: copy before $was"
    if [ $was = none ]; then
        mk cache sh/a.txt sh/keep.txt
    else
        copied sh/a.txt sh/keep.txt
        printf 'newer\n' >/mnt/cache/sh/a.txt
    fi
    apart
    standin cp "echo cp >>'$T/copies'"
    rm -f "$T/copies"
    after_first_rsync 'rm /mnt/cache/sh/a.txt'
    row 'sync from primary' f sh/a.txt | list
    SYNC_RECORD_OK=yes
    run_moves
    share_is
    check "it is not copied first" no "$([ -e "$T/copies" ] && echo yes || echo no)"
    log_count 1 'Gone as it was synchronized, so its copy goes too: "/mnt/disk1/sh/a.txt"'
    : | list
    prune
    share_is
    [ $was = none ] || copies_are sh sh/keep.txt
    counter STALESHOWN 0
    log_lacks Warning
    together
done

out "a file saved over the copy of one deleted as it is synchronized stays, as the share's own"
mk cache sh/a.txt sh/keep.txt
apart
after_first_rsync 'rm /mnt/cache/sh/a.txt'
row 'sync from primary' f sh/a.txt | list
SYNC_RECORD_OK=yes
noted=$(declare -f syncRecordNote)
eval "${noted/syncRecordNote/noteOf}"
syncRecordNote() { noteOf "$@"; printf 'mine\n' >/mnt/disk1/sh/a.txt; }
run_moves
eval "$noted"
share_is a.txt
content_is /mnt/disk1/sh/a.txt mine
log_lacks 'its copy goes too'
no_part
together

out "the copy of a file stays when its pool goes as it is synchronized"
mk cache sh/a.txt
apart
after_first_rsync 'mv /mnt/cache /mnt/none'
plan sh/a.txt
run_moves
share_is a.txt
mv /mnt/none /mnt/cache
together

out "the names of a hardlink group stay one file out of the share, and a link stays a link"
mk cache sh/a.txt
ln /mnt/cache/sh/a.txt /mnt/cache/sh/b.txt
ln -s nowhere /mnt/cache/sh/l
apart
plan sh/a.txt sh/b.txt sh/l
run_moves
share_is
copies_are sh sh/a.txt sh/b.txt sh/l
one_file "/mnt/disk1/$OUT/sh/a.txt" "/mnt/disk1/$OUT/sh/b.txt"
check "the link's copy leads where the link does" nowhere "$(readlink "/mnt/disk1/$OUT/sh/l")"
no_part

out "Resynchronize sends no file whose copy out of the share is as the file, and notes it again"
copied sh/a.txt sh/b.txt
: >"$SYNC_RECORD"
printf 'newer\n' >/mnt/cache/sh/b.txt
old sh/a.txt sh/b.txt
touch -d "$OLD" "/mnt/disk1/$OUT/sh/a.txt"
# its mode changed since the sync
chmod 640 /mnt/cache/sh/a.txt
was=$(stat -c %i "/mnt/disk1/$OUT/sh/a.txt")
apart
plan sh/a.txt sh/b.txt
actions $'sync unrecorded from primary: sh/a.txt\nsync unrecorded from primary: sh/b.txt'
run_moves
share_is
copies_are sh sh/a.txt sh/b.txt
content_is "/mnt/disk1/$OUT/sh/b.txt" newer
content_is "/mnt/disk1/$OUT/sh/a.txt" x
check "the copy as its file is not written again" "$was" "$(stat -c %i "/mnt/disk1/$OUT/sh/a.txt")"
check "the copy has its file's mode" 640 "$(stat -c %a "/mnt/disk1/$OUT/sh/a.txt")"
recorded user0/sh/a.txt user0/sh/b.txt
counter MOVEDFILES 2
counter NOTMOVEDFILES 0
counter REMAINING_CACHE_FILES 0
log_count 1 'Already synchronized'

for was in two one; do
    out "Resynchronize leaves the names of a hardlinked file one copy out of the share: before, $was"
    copied sh/a.txt sh/b.txt
    : >"$SYNC_RECORD"
    ln -f /mnt/cache/sh/a.txt /mnt/cache/sh/b.txt
    touch -d "$OLD" /mnt/cache/sh/a.txt "/mnt/disk1/$OUT/sh/a.txt" "/mnt/disk1/$OUT/sh/b.txt"
    [ $was = two ] || ln -f "/mnt/disk1/$OUT/sh/a.txt" "/mnt/disk1/$OUT/sh/b.txt"
    apart
    plan sh/a.txt sh/b.txt
    run_moves
    share_is
    copies_are sh sh/a.txt sh/b.txt
    one_file "/mnt/disk1/$OUT/sh/a.txt" "/mnt/disk1/$OUT/sh/b.txt"
    log_count "$([ $was = two ] && echo 0 || echo 1)" 'Already synchronized'
    recorded user0/sh/a.txt user0/sh/b.txt
    counter NOTMOVEDFILES 0
    no_part
done

out "the copies an older version left in the share go out of it at the end of a run, each folder's date kept"
inside sh/d/a.txt sh/d/b.txt sh/c.txt
touch -d @1500000000 /mnt/user0/sh/d
touch -d @1400000000 /mnt/user0/sh
apart
: | list
TESTMODE=yes prune
share_is c.txt d d/a.txt d/b.txt
log_count 1 'TEST MODE: [sh] would take 3 synchronized copies out of the share'
standin cp "grep -c 'this can take long' '$MOVER_LOG' >>'$T/said'"
rm -f "$T/said"
prune
share_is d
copies_are sh sh/c.txt sh/d sh/d/a.txt sh/d/b.txt
no_part
check "the folders on the array keep their dates" "1400000000 1500000000" "$(stat -c %Y /mnt/user0/sh /mnt/user0/sh/d | paste -sd' ')"
log_count 1 '[sh] each copy that goes out of the share on disk1 is copied, as its folder is a file system of its own there: this can take long'
check "the log said so before the first" 1 "$(sort -u "$T/said")"
log_lacks Warning
rm /mnt/cache/sh/c.txt
prune
copies_are sh sh/d sh/d/a.txt sh/d/b.txt

out "a folder that is a file system of its own in a share that is none: a changed file is copied out of it once, never back into it"
copied sh/db/a.txt
printf 'newer\n' >/mnt/cache/sh/db/a.txt
apart sh/db
standin cp "echo cp >>'$T/copies'"
rm -f "$T/copies"
plan sh/db/a.txt
run_moves
share_is db
content_is "/mnt/disk1/$OUT/sh/db/a.txt" newer
no_part
check "one copy was made" cp "$(cat "$T/copies")"
together

out "a folder that is a file system of its own in a share that is none keeps its copies before Unraid 6.12.6"
mk cache sh/db/a.txt
apart sh/db
UNRAID_VERSION=6.12.5
plan sh/db/a.txt
run_moves
share_is db db/a.txt
log_count 1 "$STAYS"
log_has 'ZFS before Unraid 6.12.6'
UNRAID_VERSION=7.2.0
together

out "a copy that takes less room than its size goes out where only its size does not fit"
mk cache sh/a.txt
truncate -s 1M /mnt/cache/sh/a.txt
copy_of sh/a.txt
line_of sh/a.txt >>"$SYNC_RECORD"
apart
# 200 KiB free
standin stat "[ \"\$1 \$2\" != '-f -c' ] || { echo '200 1024'; exit; }
$(sed '1d;$d' "$T/bin/stat" 2>/dev/null)"
: | list
prune
share_is
copies_are sh sh/a.txt
log_lacks Warning
together

out "a copy whose inode an earlier hardlinked one had, of the same size and date, keeps what it holds"
mk cache sh/a.txt
ln /mnt/cache/sh/a.txt /mnt/cache/sh/b.txt
printf 'z\n' >/mnt/cache/sh/c.txt
old sh/a.txt sh/c.txt
apart
# the array gives each copy the inode number 7
standin stat "[[ \"\$2\" != %d:%i\\|* ]] || { \"\$(PATH=\${PATH#*:} command -v stat)\" \"\$@\" | sed -E 's/^([0-9]+):[0-9]+/9\1:7/'; exit; }
$(sed '1d;$d' "$T/bin/stat" 2>/dev/null)"
plan sh/a.txt sh/b.txt sh/c.txt
run_moves
share_is
one_file "/mnt/disk1/$OUT/sh/a.txt" "/mnt/disk1/$OUT/sh/b.txt"
content_is "/mnt/disk1/$OUT/sh/c.txt" z
together

out "test mode, Unraid's move: a due file whose copy stays out of the share moves with that tool" movefilesTool move
copied sh/a.txt
apart
row 'move from primary' f sh/a.txt | list
SYNC_RECORD_OK=yes TESTMODE=yes
run_moves
log_lacks 'as with the Rsync tool'
together

for by in sync end; do
    out "a file renamed as its copy goes out of the share keeps that copy, as the share shows it: $by of a run"
    mk cache sh/b.txt
    if [ $by = sync ]; then
        mk cache sh/a.txt
        plan sh/a.txt sh/b.txt
    else
        inside sh/a.txt sh/b.txt
        : | list
    fi
    apart
    # shellcheck disable=SC2016 # the stand-in expands its own
    standin cp '"$(PATH=${PATH#*:} command -v cp)" "$@"; [[ "${@: -2:1}" != */a.txt ]] || mv /mnt/cache/sh/a.txt /mnt/cache/sh/new.txt; exit'
    if [ $by = sync ]; then run_moves; else prune; fi
    share_is a.txt
    copies_are sh sh/b.txt
    no_part
    log_count 1 "$STAYS"
    log_has 'its file was deleted, moved or renamed as it was copied'
    # a later run takes it for the share's own
    together
    apart
    : | list
    prune
    share_is a.txt
    copies_are sh sh/b.txt
    together
done

for why in room fails dies changes old; do
    out "a copy that cannot go out stays whole in the share, no older one stays out of it, and the log says why once: $why"
    copied sh/a.txt sh/b.txt
    printf 'newer\n' | tee /mnt/cache/sh/a.txt >/mnt/cache/sh/b.txt
    apart
    case $why in
    room)
        # the file system out of the share has 5 bytes free
        standin stat "[ \"\$1 \$2\" != '-f -c' ] || { echo '5 1'; exit; }
$(sed '1d;$d' "$T/bin/stat")"
        said='not enough free space'
        ;;
    fails)
        # shellcheck disable=SC2016 # the stand-in expands its own
        standin cp 'printf n >"${!#}"; echo "cp: error writing: Input/output error" >&2; exit 1'
        said='cp: error writing: Input/output error'
        ;;
    dies)
        # shellcheck disable=SC2016 # as above
        standin cp 'kill -KILL $$'
        said='cp ended before it was done'
        ;;
    changes)
        # shellcheck disable=SC2016 # as above
        standin cp 'touch -d @1600000000 -- "${@: -2:1}.new"; "$(PATH=${PATH#*:} command -v cp)" "$@" && touch -d @1600000000 -- "${@: -2:1}" && rm -- "${@: -2:1}.new"; exit'
        said='it changed as it was copied'
        ;;
    old) UNRAID_VERSION=6.12.5 said='ZFS before Unraid 6.12.6' ;;
    esac
    rows() { local p; for p in a b; do row 'sync from primary' f sh/$p.txt; done; }
    rows | list
    SYNC_RECORD_OK=yes
    run_moves
    share_is a.txt b.txt
    content_is /mnt/user0/sh/a.txt newer
    copies_are sh
    no_part
    log_count 1 "$STAYS"
    log_has "$said"
    counter MOVEDFILES 2
    [ $why = changes ] || recorded user0/sh/a.txt user0/sh/b.txt
    # at the end of a later run
    : | list
    prune
    share_is a.txt b.txt
    [ $why = changes ] || log_count 1 "$STAYS"
    if [ $why = old ]; then
        TESTMODE=yes prune
        log_lacks 'synchronized copies out of the share'
    fi
    together
    UNRAID_VERSION=7.2.0
done

# the run is stopped as the copy goes out of the share
for who in run plugin; do
    out "a stop ($who) as a copy goes out ends that copy, leaves the whole one in the share, and a later run takes it out"
    copied sh/a.txt sh/b.txt
    printf 'newer\n' >/mnt/cache/sh/a.txt
    apart
    row 'sync from primary' f sh/a.txt | list
    SYNC_RECORD_OK=yes
    as_a_run
    # shellcheck disable=SC2016 # the stand-in expands its own
    standin cp "printf n >\"\${!#}\"; $([ "$who" = run ] || echo "trap '' TERM;") $(stop_hook "$who")
[ $who = plugin ] || exec -a cp sleep 60"
    at=$SECONDS
    run_moves 'processTheMoves did not return'
    . "$T/funcs.sh"
    check "the run does not wait for the copy" yes "$([ $((SECONDS - at)) -lt 30 ] && echo yes)"
    [ "$who" = run ] || for _ in $(seq 100); do grep -qs 'mover: stopped' "$T/stop.out" && break; sleep 0.1; done
    rm -f "$T/stop.out" "$T/bin/cp"
    hash -r
    share_is a.txt
    content_is /mnt/user0/sh/a.txt newer
    no_part
    log_count 1 "$STAYS"
    log_has 'the run was stopped'
    : | list
    prune
    share_is
    copies_are sh sh/a.txt sh/b.txt
    content_is "/mnt/disk1/$OUT/sh/a.txt" newer
    recorded user0/sh/a.txt user0/sh/b.txt
done

out "a pause holds the copy that goes out of the share, and Resume lets it go on"
mk cache sh/a.txt
apart
# the helper renames itself, or copyPids would hold it as the copy
standin cp "echo $$ >'$PAUSEFILE'; (printf helper >/proc/self/comm; sleep 3; rm -f '$PAUSEFILE') </dev/null >/dev/null 2>&1 & sleep 2"
plan sh/a.txt
run_moves
share_is
copies_are sh sh/a.txt
log_count 1 'Paused: the copy waits for Resume'
log_count 1 'Resumed after'

out "the copies of a share whose primary folder was made anew go back into the share as its files, over nothing that is there"
copied sh/d/a.txt sh/b.txt sh/c.txt
rm -r /mnt/cache/sh && mk cache sh/new.txt
printf 'theirs\n' >/mnt/user0/sh/c.txt
apart
: | list
prune 1500000000.000000000
share_is b.txt c.txt d d/a.txt
content_is /mnt/user0/sh/c.txt theirs
content_is /mnt/user0/sh/d/a.txt x
gone "/mnt/disk1/$OUT/sh/b.txt"
gone "/mnt/disk1/$OUT/sh/d/a.txt"
no_part
recorded

together
out "copies that cannot go back for want of room are named up to the log's limit for a list, the rest counted"
many=()
for i in {1..120}; do many+=("sh/f$i.txt"); done
copied "${many[@]}"
rm -r /mnt/cache/sh
mk cache sh/new.txt
apart
standin stat "[ \"\$1 \$2\" != '-f -c' ] || { echo '0 1'; exit; }
$(sed '1d;$d' "$T/bin/stat" 2>/dev/null)"
: | list
prune 1500000000.000000000
log_count 100 'Warning: could not put'
log_count 1 'Also not put back: 20 more copies, not listed'
log_lacks "as the share's files"
together

finish
