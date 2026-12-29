#!/bin/bash
# shellcheck disable=SC2034 # the settings set here are read by age_mover's functions, sourced from funcs.sh
# The synchronized copies out of their share: a run puts each in .mover_tuning_copies on its own disk, takes it back for a
# sync or move of its file, and removes it there once its file is gone.
. "$(dirname "$0")/lib.sh"
. "$(dirname "$0")/record_lib.sh"
OUT=$COPIES_DIR

# out <case> [key value]...: begin, with the array as /mnt/user0 shows it on a server of one disk: what disk1 holds
out() {
    begin "$1" synchronizeCache yes "${@:2}"
    rmdir /mnt/user0 && mkdir -p /mnt/disk1 "$T/record" && ln -s disk1 /mnt/user0
}
# share_is [path]...: exactly these names in share sh on the array, which the share shows once their files are gone
share_is() { check "share sh on the array holds exactly${*:+ $*}" "$( (($#)) && printf '%s\n' "$@" | LC_ALL=C sort)" "$(tree user0/sh)"; }
# copies_are [share/path]...: exactly these files and folders out of the shares
copies_are() { check "$OUT holds exactly${*:+ $*}" "$( (($#)) && printf '%s\n' "$@" | LC_ALL=C sort)" "$(tree "user0/$OUT")"; }
# the moves end as a run's do, with the trap openRun sets before them; funcs.sh undoes it
# shellcheck disable=SC2329 # processTheMoves calls it
as_a_run() { force_turbo() { trap runExit EXIT; }; }
# copied <share/path>...: a kept file on the primary and its recorded copy out of the share, as a run leaves them
copied() {
    local p
    for p; do mk cache "$p" && copy_of "$p" && line_of "$p" >>"$SYNC_RECORD" && take_out "$p"; done
}
take_out() { mkdir -p "/mnt/user0/$OUT/${1%/*}" && mv "/mnt/user0/$1" "/mnt/user0/$OUT/$1"; }
# prune [origin]: a run of the listed rows that checks share sh for stale copies
prune() {
    grep -q '[|][|]user0/sh$' "$SYNC_RECORD" || printf 'cache|%s||user0/sh\n' "${1:-$(stat -c %.9W /mnt/cache/sh)}" >>"$SYNC_RECORD"
    PRUNE_SHARES='cache|user0|sh' SYNC_RECORD_OK=yes
    run_moves
}

out "a synchronized file's copy goes out of the share, its folder keeps its date"
mk cache sh/d/a.txt
old sh/d/a.txt
touch -d @1500000000 /mnt/cache/sh/d
plan sh/d/a.txt
actions "sync unrecorded from primary: sh/d/a.txt"
run_moves
cache_is sh sh/d sh/d/a.txt
share_is d
copies_are sh sh/d sh/d/a.txt
content_is "/mnt/disk1/$OUT/sh/d/a.txt" x
recorded user0/sh/d/a.txt
check "$OUT is root's alone" "700 0:0" "$(stat -c '%a %u:%g' "/mnt/disk1/$OUT")"
check "the folder on the array has its file's folder's date" 1500000000 "$(stat -c %Y /mnt/user0/sh/d)"
counter MOVEDFILES 1
log_lacks Warning
plan sh/d/a.txt
actions "keep on primary: sh/d/a.txt"

out "a file changed since its sync goes over its copy, which is out of the share again"
copied sh/d/a.txt
printf 'newer\n' >/mnt/cache/sh/d/a.txt
row 'sync from primary' f sh/d/a.txt | list
SYNC_RECORD_OK=yes
run_moves
share_is d
copies_are sh sh/d sh/d/a.txt
content_is "/mnt/disk1/$OUT/sh/d/a.txt" newer
recorded user0/sh/d/a.txt
counter MOVEDFILES 1

out "an older copy on another disk goes once a newer one is out of the share"
copied sh/a.txt
mkdir -p "/mnt/disk2/$OUT/sh" && printf 'older\n' >"/mnt/disk2/$OUT/sh/a.txt"
printf 'newer\n' >/mnt/cache/sh/a.txt
row 'sync from primary' f sh/a.txt | list
SYNC_RECORD_OK=yes
run_moves
content_is "/mnt/disk1/$OUT/sh/a.txt" newer
gone "/mnt/disk2/$OUT/sh/a.txt"

out "a file deleted from the primary shows nothing at its name, and the next run removes its copy"
copied sh/keep.txt sh/d/a.txt
rm /mnt/cache/sh/d/a.txt
share_is d
: | list
prune
share_is
copies_are sh sh/keep.txt
recorded user0/sh/keep.txt
counter STALEREMOVED 1
log_has "Removed \"/mnt/disk1/$OUT/sh/d/a.txt\", the copy of a file gone from \"/mnt/cache/sh\""

out "a deleted file's folder in the share stays while it holds anything"
copied sh/keep.txt sh/d/e/a.txt
rm -r /mnt/cache/sh/d
mk user0 sh/d/theirs.txt
: | list
prune
share_is d d/theirs.txt
copies_are sh sh/keep.txt

out "a file put in the share at a deleted file's name stays when the deleted file's copy goes"
copied sh/keep.txt sh/a.txt
rm /mnt/cache/sh/a.txt
printf 'theirs\n' >/mnt/user0/sh/a.txt
: | list
prune
share_is a.txt
content_is /mnt/user0/sh/a.txt theirs
copies_are sh sh/keep.txt
recorded user0/sh/keep.txt

for how in sync move gone; do
    out "a link whose copy is out of the share became a folder: nothing goes through that copy to where the link led ($how)"
    copied sh/keep.txt
    mkdir -p /mnt/other/theirs /mnt/cache/sh && printf 'theirs\n' >/mnt/other/theirs/own.txt
    # its line first, so the clean-up meets it before the link's
    [ $how != gone ] || { mk user0 sh/l/own.txt && line_of sh/l/own.txt >>"$SYNC_RECORD" && rm -r /mnt/user0/sh/l; }
    ln -s /mnt/other/theirs /mnt/cache/sh/l && copy_of sh/l && line_of sh/l >>"$SYNC_RECORD" && take_out sh/l
    rm /mnt/cache/sh/l && mk cache sh/l/own.txt
    [ $how != gone ] || rm /mnt/cache/sh/l/own.txt
    case $how in sync) row 'sync unrecorded from primary' f sh/l/own.txt ;; move) row 'move from primary' f sh/l/own.txt ;; esac | list
    prune
    content_is /mnt/other/theirs/own.txt theirs
    holds other theirs theirs/own.txt
    case $how in
    # the clean-up removes the link's copy, so own.txt's goes out at the run's end
    sync) copies_are sh sh/keep.txt sh/l sh/l/own.txt && share_is l && log_lacks "stays in the share" ;;
    move) copies_are sh sh/keep.txt && share_is l l/own.txt ;;
    gone) copies_are sh sh/keep.txt && share_is ;;
    esac
done

for tool in rsync move; do
    out "a due file moves over its copy and leaves none out of the share: tool $tool" movefilesTool $tool
    copied sh/d/a.txt
    printf 'newer\n' >/mnt/cache/sh/d/a.txt
    # Synchronize was turned off since
    [ "$tool" = rsync ] || SHARE_SYNC_SETTINGS=$'no|0|sh\n'
    row 'move from primary' f sh/d/a.txt | list
    SYNC_RECORD_OK=yes
    run_moves
    share_is d d/a.txt
    content_is /mnt/user0/sh/d/a.txt newer
    gone /mnt/cache/sh/d/a.txt
    gone "/mnt/disk1/$OUT/sh/d/a.txt"
    counter NOTMOVEDFILES 0
done

out "a due file that does not move has its copy out of the share again"
copied sh/a.txt
printf 'newer\n' >/mnt/cache/sh/a.txt
standin rsync 'exit 23'
row 'move from primary' f sh/a.txt | list
SYNC_RECORD_OK=yes
run_moves
there /mnt/cache/sh/a.txt
share_is
copies_are sh sh/a.txt
recorded user0/sh/a.txt
counter NOTMOVEDFILES 1

out "a copy the record lost, as after a power cut, is the sync's own: its changed file goes over it"
copied sh/a.txt
: >"$SYNC_RECORD"
printf 'newer\n' >/mnt/cache/sh/a.txt
old sh/a.txt
plan sh/a.txt
actions "sync unrecorded from primary: sh/a.txt"
run_moves
share_is
copies_are sh sh/a.txt
content_is "/mnt/disk1/$OUT/sh/a.txt" newer
recorded user0/sh/a.txt
counter SYNCCONFLICTFILES 0

out "a due file moves over its copy when the record lost it too"
copied sh/a.txt
: >"$SYNC_RECORD"
printf 'newer\n' >/mnt/cache/sh/a.txt
row 'move from primary' f sh/a.txt | list
SYNC_RECORD_OK=yes
run_moves
share_is a.txt
content_is /mnt/user0/sh/a.txt newer
gone /mnt/cache/sh/a.txt
copies_are sh

out "a different file in the share at a synchronized file's name is left, and so is the copy"
copied sh/a.txt
printf 'theirs\n' >/mnt/user0/sh/a.txt
printf 'newer\n' >/mnt/cache/sh/a.txt
old sh/a.txt
: >"$SYNC_RECORD"
plan sh/a.txt
run_moves
content_is /mnt/user0/sh/a.txt theirs
content_is "/mnt/disk1/$OUT/sh/a.txt" x
counter SYNCCONFLICTFILES 1

out "a changed file never goes over a different file in the share at its name, the record whole"
copied sh/a.txt
printf 'theirs\n' >/mnt/user0/sh/a.txt
printf 'newer\n' >/mnt/cache/sh/a.txt
row 'sync from primary' f sh/a.txt | list
SYNC_RECORD_OK=yes
run_moves
share_is a.txt
content_is /mnt/user0/sh/a.txt theirs
content_is "/mnt/disk1/$OUT/sh/a.txt" x
counter SYNCCONFLICTFILES 1
log_has 'Not synchronized: something else is already at "/mnt/user0/sh/a.txt"'

for stays in no yes; do
    out "a file moved from another pool to the array takes its old copy with it; one that stays takes nothing: stays $stays"
    copied sh/a.txt
    mkdir -p /mnt/other/sh && mv /mnt/cache/sh/a.txt /mnt/other/sh/a.txt
    printf 'newer\n' >/mnt/other/sh/a.txt
    [ "$stays" = no ] || { standin rsync 'exit 23'; printf 'theirs\n' >/mnt/user0/sh/a.txt; }
    row 'move unattended to secondary' f sh/a.txt | list
    SYNC_RECORD_OK=yes
    run_moves
    if [ "$stays" = no ]; then
        content_is /mnt/user0/sh/a.txt newer
        copies_are sh
    else
        there /mnt/other/sh/a.txt
        content_is /mnt/user0/sh/a.txt theirs
        content_is "/mnt/disk1/$OUT/sh/a.txt" x
    fi
done

out "a file moved from another pool leaves the copy of the primary's own file at its name"
copied sh/a.txt
mkdir -p /mnt/other/sh && printf 'older\n' >/mnt/other/sh/a.txt
row 'move unattended to secondary' f sh/a.txt | list
SYNC_RECORD_OK=yes
run_moves
gone /mnt/other/sh/a.txt
content_is /mnt/user0/sh/a.txt older
content_is "/mnt/disk1/$OUT/sh/a.txt" x

out "the names of a hardlink group stay one file out of the share"
mk cache sh/a.txt
ln /mnt/cache/sh/a.txt /mnt/cache/sh/b.txt
plan sh/a.txt sh/b.txt
run_moves
share_is
copies_are sh sh/a.txt sh/b.txt
one_file "/mnt/disk1/$OUT/sh/a.txt" "/mnt/disk1/$OUT/sh/b.txt"

out "a stop while a file is copied leaves its copy out of the share"
mk cache sh/a.txt
plan sh/a.txt
after_first_rsync "touch '$SOFTSTOPFILE'"
run_moves
share_is
copies_are sh sh/a.txt

# the run is stopped as rsync ends, before it notes the copy
for who in run plugin; do
    out "a stop ($who) as a changed file is copied leaves its copy out of the share"
    copied sh/a.txt
    printf 'newer\n' >/mnt/cache/sh/a.txt
    row 'sync from primary' f sh/a.txt | list
    SYNC_RECORD_OK=yes
    as_a_run
    if [ "$who" = plugin ]; then after_first_rsync "trap '' TERM; $(stop_hook plugin)"; else after_first_rsync "$(stop_hook run)"; fi
    run_moves 'processTheMoves did not return'
    . "$T/funcs.sh"
    [ "$who" = run ] || for _ in $(seq 100); do grep -qs 'mover: stopped' "$T/stop.out" && break; sleep 0.1; done
    rm -f "$T/stop.out"
    share_is
    copies_are sh sh/a.txt
    recorded user0/sh/a.txt
done

out "a stopped run whose after script waits for another mover leaves the share to it"
copied sh/a.txt
printf 'newer\n' >/mnt/cache/sh/a.txt
row 'sync from primary' f sh/a.txt | list
SYNC_RECORD_OK=yes AFTER_DUE=$T/after.sh
printf '#!/bin/bash\necho ran >"%s"\n' "$T/after.ran" >"$T/after.sh" && chmod 755 "$T/after.sh"
as_a_run
# the other mover has moved the file by the time it ends: the one in the share is its only one
after_first_rsync "(exec -a with_scripts sleep 2) </dev/null >/dev/null 2>&1 & echo \$! >'$T/scripts.pid'; rm /mnt/cache/sh/a.txt; $(stop_hook run)"
run_moves 'processTheMoves did not return'
. "$T/funcs.sh"
content_is "$T/after.ran" ran
share_is a.txt
content_is /mnt/user0/sh/a.txt newer
rm -f "$T/after.sh" "$T/after.ran" "$T/scripts.pid"
AFTER_DUE=""

for why in link dataset; do
    out "copies that cannot go out stay in the share, and the log says so once: $why"
    mk cache sh/a.txt sh/b.txt
    tried="case \"\$*\" in *' /mnt/disk1/sh/'[ab].txt) echo \"\${!#}\" >>'$T/tries' ;; esac"
    if [ "$why" = link ]; then
        mkdir "$T/elsewhere.$why" && ln -s "$T/elsewhere.$why" "/mnt/disk1/$OUT"
        standin stat "$tried"
        said='is a link'
    else
        # a stand-in stat: the share's folder on another file system, as a ZFS dataset
        standin stat "$tried; case \"\$*\" in '-c %d -- /mnt/disk1/$OUT /mnt/disk1/sh/'*) printf '1\\n2\\n'; exit ;; '-c %d -- /mnt/disk1/sh') echo 2; exit ;; esac"
        said='the share is a file system of its own there'
    fi
    plan sh/a.txt sh/b.txt
    run_moves
    share_is a.txt b.txt
    recorded user0/sh/a.txt user0/sh/b.txt
    log_count 1 'stays in the share, which shows it once its file is deleted, moved or renamed'
    log_has "$said"
    counter MOVEDFILES 2
    # at the end of a later run
    rm -f "$T/tries"
    : | list
    prune
    share_is a.txt b.txt
    log_count 1 'stays in the share, which shows it once its file is deleted, moved or renamed'
    log_lacks 'taking the synchronized copies'
    check "one copy of the share is looked at, no other after it" 1 "$(sort -u "$T/tries" | wc -l | tr -d ' ')"
    if [ "$why" = dataset ]; then
        TESTMODE=yes prune
        log_lacks 'synchronized copies out of the share'
    fi
    rm -f "$T/bin/stat" "$T/tries"
    hash -r
done

out "a stopped run says that the copy of the file in hand stays in the share"
copied sh/a.txt
printf 'newer\n' >/mnt/cache/sh/a.txt
row 'sync from primary' f sh/a.txt | list
SYNC_RECORD_OK=yes
as_a_run
after_first_rsync "mv '/mnt/disk1/$OUT' '$T/elsewhere.stop' && ln -s '$T/elsewhere.stop' '/mnt/disk1/$OUT'; $(stop_hook run)"
run_moves 'processTheMoves did not return'
. "$T/funcs.sh"
share_is a.txt
log_has 'Warning: the synchronized copy "/mnt/disk1/sh/a.txt" stays in the share'

# inside <share/path>...: a kept file and its recorded copy in the share, as a version without the folder left them
inside() { local p; for p; do mk cache "$p" && copy_of "$p" && line_of "$p" >>"$SYNC_RECORD"; done; }

out "the copies an older version left in the share go out of it at the end of a run with nothing to move, each folder's date kept"
inside sh/d/a.txt sh/d/b.txt sh/c.txt
touch -d @1500000000 /mnt/user0/sh/d
touch -d @1400000000 /mnt/user0/sh
was=$(grep -v '[|][|]' "$SYNC_RECORD")
: | list
prune
share_is d
copies_are sh sh/c.txt sh/d sh/d/a.txt sh/d/b.txt
cache_is sh sh/c.txt sh/d sh/d/a.txt sh/d/b.txt
check "the record's lines stay" "$was" "$(grep -v '[|][|]' "$SYNC_RECORD")"
check "the folders on the array keep their dates" "1400000000 1500000000" "$(stat -c %Y /mnt/user0/sh /mnt/user0/sh/d | paste -sd' ')"
log_count 1 "[sh] taking the synchronized copies that user0 still holds in the share out of it, to $OUT on their disk or pool"
rm /mnt/cache/sh/c.txt
share_is d
prune
copies_are sh sh/d sh/d/a.txt sh/d/b.txt
log_lacks 'taking the synchronized copies'

for pool in cache other; do
    out "the copy an older version left in the share goes out of it when a folder on pool $pool took its file's name there, and the next run removes it"
    inside sh/keep.txt sh/a
    rm /mnt/cache/sh/a
    mk $pool sh/a/in.txt
    shown_from $pool
    : | list
    prune
    share_is
    copies_are sh sh/a sh/keep.txt
    recorded user0/sh/a user0/sh/keep.txt
    counter STALEREMOVED 0
    counter STALESHOWN 0
    prune
    share_is
    copies_are sh sh/keep.txt
    recorded user0/sh/keep.txt
    counter STALEREMOVED 1
done

out "a copy the share shows, not the folder another pool holds at its name, stays as the share's file"
inside sh/keep.txt sh/a
rm /mnt/cache/sh/a
mk other sh/a/in.txt
shown_from user0
: | list
prune
share_is a
copies_are sh sh/keep.txt
recorded user0/sh/keep.txt
counter STALESHOWN 1

out "the copy of a link to a folder, which the share shows since the link is gone, stays as the share's"
mkdir -p /mnt/cache/sh "$T/linked"
ln -s "$T/linked" /mnt/cache/sh/l
copy_of sh/l && line_of sh/l >>"$SYNC_RECORD"
inside sh/keep.txt
rm /mnt/cache/sh/l
shown_from user0
: | list
prune
share_is l
copies_are sh sh/keep.txt
recorded user0/sh/keep.txt
counter STALESHOWN 1

for what in file link; do
    out "a copy an older version left in a folder whose name a $what has now goes out of the share, then away, and the $what is synchronized"
    inside sh/keep.txt sh/d/a.txt
    rm -r /mnt/cache/sh/d
    if [ $what = file ]; then mk cache sh/d; else ln -s nowhere /mnt/cache/sh/d; fi
    shown_from cache
    : | list
    prune
    copies_are sh sh/d sh/d/a.txt sh/keep.txt
    counter STALESHOWN 0
    log_lacks 'the share shows this copy'
    : | list
    prune
    share_is
    copies_are sh sh/keep.txt
    counter STALEREMOVED 1
    plan sh/d
    run_moves
    copies_are sh sh/d sh/keep.txt
    recorded user0/sh/d user0/sh/keep.txt
done

for what in file folder; do
    out "a copy the share shows since the $what over it went while the run took other copies out stays in the share"
    inside sh/a.txt sh/b sh/keep.txt
    if [ $what = file ]; then
        hook="$(command -v mv) /mnt/cache/sh/b /mnt/cache/sh/c"
    else
        rm /mnt/cache/sh/b && mk cache sh/b/in.txt
        hook='rm -r /mnt/cache/sh/b'
    fi
    shown_from cache
    standin mv "case \"\$*\" in *'/$OUT/sh/a.txt') $hook ;; esac"
    : | list
    prune
    rm -f "$T/bin/mv" /mnt/cache/sh/c
    hash -r
    share_is b
    recorded user0/sh/a.txt user0/sh/b user0/sh/keep.txt
    rm /mnt/user && shown_from user0
    : | list
    prune
    share_is b
    copies_are sh sh/a.txt sh/keep.txt
    counter STALESHOWN 1
done

for why in link dataset changed unread; do
    out "a copy that cannot go out of the share, in the way of a folder that took its file's name, is named and counted by each run: $why"
    inside sh/keep.txt sh/a sh/b
    rm /mnt/cache/sh/a
    mk cache sh/a/in.txt
    shown_from cache
    in_share=(a b keep.txt)
    case $why in
    link)
        mkdir "$T/elsewhere.way" && ln -s "$T/elsewhere.way" "/mnt/disk1/$OUT"
        said="\"/mnt/disk1/$OUT\" is a link"
        ;;
    dataset)
        standin stat "case \"\$*\" in '-c %d -- /mnt/disk1/$OUT /mnt/disk1/sh/'*) printf '1\\n2\\n'; exit ;; '-c %d -- /mnt/disk1/sh') echo 2; exit ;; esac"
        said='the share is a file system of its own there'
        ;;
    changed)
        printf 'theirs\n' >/mnt/user0/sh/a
        said='it changed since its sync or was put there after it, or a link leads to it' in_share=(a)
        ;;
    unread)
        standin stat "case \"\$*\" in *'%s|%.9Y -- /mnt/disk1/sh/a') echo \"stat: cannot stat '/mnt/disk1/sh/a': Input/output error\" >&2; exit 1 ;; esac"
        said="stat: cannot stat '/mnt/disk1/sh/a': Input/output error" in_share=(a)
        ;;
    esac
    : | list
    for mode in yes no no; do
        # only a real run makes the folder, and so finds a link in its place
        [ "$mode$why" != yeslink ] || continue
        STALENOTREMOVED=0 TESTMODE=$mode
        prune
        recorded user0/sh/a user0/sh/b user0/sh/keep.txt
        counter STALENOTREMOVED 1
        counter STALESHOWN 0
        log_count 1 "Warning: kept \"/mnt/disk1/sh/a\" in the share, in the way of what the share shows in its place: $said"
    done
    share_is "${in_share[@]}"
    rm -f "$T/bin/stat"
    hash -r
done

out "a file in the share that is not the recorded copy, or that a link leads to, stays at the end of a run"
inside sh/a.txt sh/keep.txt sh/ln/f.txt
printf 'theirs\n' >/mnt/user0/sh/a.txt
mv /mnt/user0/sh/ln /mnt/user0/sh/real && ln -s real /mnt/user0/sh/ln
: | list
prune
share_is a.txt ln real real/f.txt
content_is /mnt/user0/sh/a.txt theirs
copies_are sh sh/keep.txt

out "a soft stop leaves the copies still in the share for a later run"
inside sh/a.txt sh/b.txt
standin mv ": >'$SOFTSTOPFILE'"
: | list
prune
rm -f "$T/bin/mv" "$SOFTSTOPFILE"
hash -r
share_is b.txt
copies_are sh sh/a.txt
prune
share_is
copies_are sh sh/a.txt sh/b.txt

out "a soft stop while copies leave a share comes after every share's removals, and Run once is used up" removeStaleCopies run-once
inside sh/a.txt sh/b.txt
copied sh2/gone.txt sh2/keep.txt
rm /mnt/cache/sh2/gone.txt
printf 'cache|%s||user0/sh2\n' "$(stat -c %.9W /mnt/cache/sh2)" >>"$SYNC_RECORD"
standin mv ": >'$SOFTSTOPFILE'"
: | list
printf 'cache|%s||user0/sh\n' "$(stat -c %.9W /mnt/cache/sh)" >>"$SYNC_RECORD"
PRUNE_SHARES=$'cache|user0|sh\ncache|user0|sh2' SYNC_RECORD_OK=yes
run_moves
rm -f "$T/bin/mv" "$SOFTSTOPFILE"
hash -r
share_is b.txt
gone "/mnt/disk1/$OUT/sh2/gone.txt"
counter STALEREMOVED 1
counter RUN_ONCE_READ "$MOVERTUNINGCFGFILE|removeStaleCopies"$'\n'

# the first sync stopped before the record had the share's folder; b.txt left keeps the share from counting as gone whole
out "a copy that could not go back at the start of a run, with no folder recorded for its share, stays at its end too"
copied sh/d/a.txt sh/b.txt
b=$(stat -c '@%.9Y' /mnt/cache/sh/b.txt)
rm -r /mnt/cache/sh /mnt/user0/sh/d
printf 'a file\n' >/mnt/user0/sh/d
mk cache sh/b.txt
touch -d "$b" /mnt/cache/sh/b.txt
PRUNE_SHARES='cache|user0|sh' SYNC_RECORD_OK=yes
plan sh/b.txt
run_moves
there "/mnt/disk1/$OUT/sh/d/a.txt"
recorded user0/sh/b.txt user0/sh/d/a.txt
counter STALEREMOVED 0

out "the first sync of a share removes no copy while zfs cannot list the datasets of a pool that may hold its file"
mk cache sh/a.txt sh/b.txt
mkdir -p /mnt/other/sh
plan sh/a.txt sh/b.txt
PRUNE_SHARES='cache|user0|sh'
echo /mnt/other >"$T/zfs"
echo list >"$T/zfs.fail"
standin rsync "case \"\$*\" in *b.txt*) rm /mnt/cache/sh/a.txt ;; esac"
run_moves
copies_are sh sh/a.txt sh/b.txt
recorded user0/sh/a.txt user0/sh/b.txt
counter STALEREMOVED 0
log_has 'Warning: [sh] its copies on user0 are kept this run, as zfs cannot list the datasets of other'

out "Test Mode counts the copies it would take out of the share, and leaves them" testmode yes
inside sh/a.txt sh/b.txt
: | list
prune
share_is a.txt b.txt
log_has "TEST MODE: [sh] would take 2 synchronized copies out of the share, to $OUT on their disk or pool"

out "the files of a folder that took a synchronized file's name have their copies out of the share once that file's is gone"
copied sh/keep.txt sh/a
rm /mnt/cache/sh/a
mk cache sh/a/in.txt
row 'sync unrecorded from primary' f sh/a/in.txt | list
prune
share_is a
copies_are sh sh/a sh/a/in.txt sh/keep.txt
recorded user0/sh/a/in.txt user0/sh/keep.txt
counter STALEREMOVED 1
log_lacks 'stays in the share'

out "a file deleted while its share's first sync runs does not come back, and one changed meanwhile keeps its copy's line"
mk cache sh/a.txt sh/b.txt sh/c.txt
plan sh/a.txt sh/b.txt sh/c.txt
PRUNE_SHARES='cache|user0|sh'
standin rsync "case \"\$*\" in *c.txt*) rm /mnt/cache/sh/a.txt; echo newer >/mnt/cache/sh/b.txt ;; esac"
run_moves
share_is
copies_are sh sh/b.txt sh/c.txt
recorded user0/sh/b.txt user0/sh/c.txt
origin "cache|$(stat -c %.9W /mnt/cache/sh)"
counter STALEREMOVED 1

out "$OUT is closed to others again after Unraid's New Permissions opened it"
copied sh/a.txt
chmod 777 "/mnt/disk1/$OUT"
mk cache sh/b.txt
row 'sync from primary' f sh/b.txt | list
SYNC_RECORD_OK=yes
run_moves
check "$OUT is root's alone" "700 0:0" "$(stat -c '%a %u:%g' "/mnt/disk1/$OUT")"

out "Test Mode puts no copy back, takes none out and removes none" testmode yes
copied sh/keep.txt sh/gone.txt
rm /mnt/cache/sh/gone.txt
printf 'newer\n' >/mnt/cache/sh/keep.txt
mk cache sh/new.txt
{ row 'sync from primary' f sh/keep.txt; row 'sync unrecorded from primary' f sh/new.txt; } | list
was=$(stat -c %.9Z "/mnt/disk1/$OUT/sh/keep.txt")
prune
check "the copy was not renamed" "$was" "$(stat -c %.9Z "/mnt/disk1/$OUT/sh/keep.txt")"
share_is
copies_are sh sh/gone.txt sh/keep.txt
content_is "/mnt/disk1/$OUT/sh/keep.txt" x
log_has "TEST MODE: Would remove \"/mnt/disk1/$OUT/sh/gone.txt\""

out "the copies of a pool that was replaced go back into the share as its files"
copied sh/d/a.txt sh/b.txt
rm -r /mnt/cache/sh /mnt/user0/sh/d
chown 99:100 /mnt/user0/sh && chmod 777 /mnt/user0/sh
mk cache sh/new.txt
: | list
prune 1.000000000
share_is b.txt d d/a.txt
check "the folder made again is as the share's own" "777 99:100" "$(stat -c '%a %u:%g' /mnt/user0/sh/d)"
gone "/mnt/disk1/$OUT/sh/b.txt"
gone "/mnt/disk1/$OUT/sh/d/a.txt"
recorded
counter STALEREMOVED 0

out "a copy of a replaced pool that cannot go back keeps the record, so no later run removes it"
copied sh/d/a.txt
rm -r /mnt/cache/sh /mnt/user0/sh/d
printf 'a file\n' >/mnt/user0/sh/d
mk cache sh/new.txt
: | list
prune 1.000000000
there "/mnt/disk1/$OUT/sh/d/a.txt"
recorded user0/sh/d/a.txt
origin 'cache|1.000000000'
log_has "could not put \"/mnt/disk1/$OUT/sh/d/a.txt\" back at \"/mnt/disk1/sh/d/a.txt\""

out "a warning about kept copies says where they are, not to delete them from the share"
copied sh/a.txt
rm /mnt/cache/sh/a.txt
: | list
prune
copies_are sh sh/a.txt
counter STALENOTREMOVED 1
log_has "the 1 copies on user0 of its files are kept, 1 of them out of the share, in $OUT on their disk or pool."
log_lacks 'delete them from the share too'

# as over SMB, the delete took the folder off the array too; with No its copies stay in the place of the file's
for action in 'sync unrecorded' move; do
    out "a file in the place of a folder whose copies are still kept arrives ($action)" removeStaleCopies no
    copied sh/keep.txt sh/d/x.txt
    rm -r /mnt/cache/sh/d /mnt/disk1/sh/d
    printf 'file\n' >/mnt/cache/sh/d
    row "$action from primary" f sh/d | list
    prune
    content_is /mnt/disk1/sh/d file
    copies_are sh sh/d sh/d/x.txt sh/keep.txt
    counter NOTMOVEDFILES 0
    counter MOVEDFILES 1
    if [ "$action" = move ]; then gone /mnt/cache/sh/d; else log_has 'Warning: the synchronized copy "/mnt/disk1/sh/d" stays in the share'; fi
done

for kind in file link; do
    out "a $kind takes the place of a folder of copies that moves emptied"
    copied sh/keep.txt sh/d/e/x.txt
    row 'move from primary' f sh/d/e/x.txt | list
    SYNC_RECORD_OK=yes
    run_moves
    copies_are sh sh/d sh/d/e sh/keep.txt
    rm -r /mnt/cache/sh/d /mnt/disk1/sh/d
    if [ $kind = file ]; then printf 'file\n' >/mnt/cache/sh/d; else ln -s keep.txt /mnt/cache/sh/d; fi
    row 'sync unrecorded from primary' f sh/d | list
    SYNC_RECORD_OK=yes
    run_moves
    share_is
    copies_are sh sh/d sh/keep.txt
    counter NOTMOVEDFILES 0
    log_lacks Warning
done

for how in 'rm /mnt/cache/sh/a.txt' 'mv /mnt/cache/sh/a.txt /mnt/cache/sh/b.txt'; do
    out "a file gone during its first copy (${how%% *}) shows nothing at its name, and the next run removes the copy"
    copied sh/keep.txt
    mk cache sh/a.txt
    row 'sync unrecorded from primary' f sh/a.txt | list
    SYNC_RECORD_OK=yes
    after_first_rsync "$how"
    run_moves
    share_is
    copies_are sh sh/a.txt sh/keep.txt
    recorded user0/sh/a.txt user0/sh/keep.txt
    counter MOVEDFILES 0
    log_has 'Gone from the source during its turn: "/mnt/cache/sh/a.txt"'
    : | list
    prune
    share_is
    copies_are sh sh/keep.txt
    recorded user0/sh/keep.txt
done

# theirs: b.txt in the share is another file, which stays; same: it is as the changed file, which then arrives
for b in theirs same; do
    out "with another file at one name of a hardlink group, none of its copies goes back into the share ($b)"
    mk cache sh/a.txt
    ln /mnt/cache/sh/a.txt /mnt/cache/sh/b.txt
    plan sh/a.txt sh/b.txt
    run_moves
    printf 'newer\n' >/mnt/cache/sh/a.txt
    if [ $b = theirs ]; then printf 'theirs\n' >/mnt/disk1/sh/b.txt; else cp -p /mnt/cache/sh/b.txt /mnt/disk1/sh/b.txt; fi
    { row 'sync from primary' f sh/a.txt; row 'sync from primary' f sh/b.txt; } | list
    SYNC_RECORD_OK=yes
    run_moves
    log_lacks 'something else is already at "/mnt/user0/sh/a.txt"'
    if [ $b = theirs ]; then
        log_has 'something else is already at "/mnt/user0/sh/b.txt"'
        share_is b.txt
        content_is /mnt/disk1/sh/b.txt theirs
        content_is "/mnt/disk1/$OUT/sh/a.txt" x
    else
        share_is
        content_is "/mnt/disk1/$OUT/sh/a.txt" newer
        content_is "/mnt/disk1/$OUT/sh/b.txt" newer
    fi
done

out "a due hardlink group moves with a copy of its file already at one name, and the copy of the other goes"
mk cache sh/a.txt
ln /mnt/cache/sh/a.txt /mnt/cache/sh/b.txt
plan sh/a.txt sh/b.txt
run_moves
cp -p /mnt/cache/sh/b.txt /mnt/disk1/sh/b.txt
{ row 'move from primary' f sh/a.txt; row 'move from primary' f sh/b.txt; } | list
SYNC_RECORD_OK=yes
run_moves
cache_is sh
share_is a.txt b.txt
gone "/mnt/disk1/$OUT/sh/a.txt"

# as after a power cut, which can cost the record its last lines
for a in changed same; do
    out "the free-space warning counts a file whose copy out of the share is not in the record when it is sent ($a)"
    copied sh/a.txt
    : >"$SYNC_RECORD"
    [ $a = same ] || printf 'newer\n' >/mnt/cache/sh/a.txt
    row 'sync unrecorded from primary' f sh/a.txt | list
    # shellcheck disable=SC2329 # warnMinimumFreeSpace calls it
    (array_disk_space() { echo "disk1 100 2"; } && warnMinimumFreeSpace >/dev/null)
    if [ $a = same ]; then log_lacks 'Minimum free space'; else log_has 'Minimum free space'; fi
done

finish
