#!/bin/bash
# A move with rsync, or a sync, onto the primary copies the file to a temporary name there, then links it to each name:
# what lands, what a different file written there meanwhile keeps, and what a failure or a stop leaves.
. "$(dirname "$0")/lib.sh"

# begin, with this file's standins removed
start() {
    rm -f "$T/bin/ln" "$T/bin/mv" "$T/bin/mktemp" "$T/bin/stat" "$T/bin/rm" "$T/bin/chown" "$T/bin/chmod" "$T/copied"
    hash -r
    begin "$@"
}
# changing_ln <source> [written|held]: an ln that first appends "more" to the source; after a link, written appends
# "written" to the new name, and held keeps it open in a process whose pid goes to $T/holder
changing_ln() {
    {
        printf '#!/bin/bash\nprintf "more\\n" >>%q\n%q "$@" || exit\n' "$1" "$(PATH=${PATH#"$T/bin:"} command -v ln)"
        # shellcheck disable=SC2016 # the stand-in expands its own $*, $@ and $!
        case $2 in
        written) printf '%s\n' 'case " $* " in *" -T "*) printf "written\n" >>"${@: -1}" ;; esac' ;;
        held)
            printf 'case " $* " in *" -T "*) sleep 60 9<"${@: -1}" >/dev/null 2>&1 & echo $! >%q\n' "$T/holder"
            echo '    for _ in {1..100}; do [ -e /proc/$!/fd/9 ] && break; sleep 0.05; done ;; esac'
            ;;
        esac
    } >"$T/bin/ln"
    chmod 755 "$T/bin/ln"
    hash -r
}

start "a different file written on the primary during each move's transfer is kept, and Notify errors only hears of it" \
    notify errorsOnly
mk disk1 sh/p/f.txt sh/p/g.txt
mkdir -p /mnt/cache/sh/p
{ row 'move from secondary' f sh/p/f.txt; row 'move from secondary' f sh/p/g.txt; } | list
# before each copy of a file, a different one at its name on the primary
standin rsync 's=${@: -2:1}; r=/mnt/cache/${s#/mnt/*/}; [ ! -f "$s" ] || [ -e "$r" ] || printf "newer edit\n" >"$r"'
run_moves
content_is /mnt/cache/sh/p/f.txt "newer edit"
content_is /mnt/cache/sh/p/g.txt "newer edit"
cache_is sh sh/p sh/p/f.txt sh/p/g.txt
holds disk1 sh sh/p sh/p/f.txt sh/p/g.txt
log_has 'Left where it is: "/mnt/disk1/sh/p/f.txt" differs from what is already at "/mnt/cache/sh/p/f.txt", which the share shows; remove the copy you do not want'
log_has 'Left where it is: "/mnt/disk1/sh/p/g.txt" differs from what is already at "/mnt/cache/sh/p/g.txt"'
counter PRIMARYCONFLICTFILES 2
counter MOVEDFILES 0
counter NOTMOVEDFILES 0
counter REMAINING_ARRAY_FILES 0
ELAPSED_TIME=' 1 sec' reportTotals
notices "$(notice_text warning 'No files moved or synchronized in 1 sec. 2 files not moved. 1 problem: 2 files not moved to Primary: something else is in their place there.' \
    '• 2 files not moved to Primary: something else is in their place there' \
    '' "$DETAILS")"
log_has '2 files were not moved to the primary storage: something else is already in their place or on their way there. If Mover Tuning logs its actions, its log shows what is in the way, for up to 100 names a run.'

start "a move after one left for a different file during its transfer still moves"
mk other sh/x/f.txt sh/y/f.txt
mkdir -p /mnt/cache/sh/y
{ row 'move unattended to primary' f sh/y/f.txt; row 'move unattended to primary' f sh/x/f.txt; } | list
standin rsync 's=${@: -2:1}; [ "$s" != /mnt/other/sh/y/f.txt ] || [ -e /mnt/cache/sh/y/f.txt ] || printf "newer edit\n" >/mnt/cache/sh/y/f.txt'
run_moves
cache_is sh sh/x sh/x/f.txt sh/y sh/y/f.txt
content_is /mnt/cache/sh/y/f.txt "newer edit"
content_is /mnt/cache/sh/x/f.txt x
check "x left the unattended storage, y stayed" "no yes" "$(for n in x y; do [ -e "/mnt/other/sh/$n/f.txt" ] && echo yes || echo no; done | paste -sd' ')"
log_count 1 'Left where it is:'
counter PRIMARYCONFLICTFILES 1
counter MOVEDFILES 1

start "a copy of the same file written on the primary during the transfer lets the move finish"
mk disk1 sh/p/f.txt
mkdir -p /mnt/cache/sh/p
row 'move from secondary' f sh/p/f.txt | list
standin rsync 's=${@: -2:1}; [ "$s" != /mnt/disk1/sh/p/f.txt ] || [ -e /mnt/cache/sh/p/f.txt ] ||
    { cp -a "$s" /mnt/cache/sh/p/f.txt; stat -c %i /mnt/cache/sh/p/f.txt >'"'$T/late'"'; }'
run_moves
cache_is sh sh/p sh/p/f.txt
check "the copy written during the transfer stays" "$(cat "$T/late" 2>&1)" "$(stat -c %i /mnt/cache/sh/p/f.txt 2>&1)"
holds disk1 sh sh/p
log_lacks 'Left where it is'
counter MOVEDFILES 1
counter PRIMARYCONFLICTFILES 0

start "a move from the secondary copies no file already on the primary, and takes both off the secondary"
mk disk1 sh/p/f.txt sh/p/g.txt
mkdir -p /mnt/cache/sh/p
cp -a /mnt/disk1/sh/p/g.txt /mnt/cache/sh/p/g.txt
g=$(stat -c %i /mnt/cache/sh/p/g.txt)
{ row 'move from secondary' f sh/p/f.txt; row 'move from secondary' f sh/p/g.txt; } | list
standin rsync "printf '%s\n' \"\${@: -2:1}\" >>'$T/copied'"
run_moves
cache_is sh sh/p sh/p/f.txt sh/p/g.txt
holds disk1 sh sh/p
check "f.txt was copied" 1 "$(grep -cx /mnt/disk1/sh/p/f.txt "$T/copied")"
# a move gives the copy already there the source's attributes through a link to it (installMode), never a new copy
check "the copy of g.txt already on the primary is the same file" "$g" "$(stat -c %i /mnt/cache/sh/p/g.txt)"
counter MOVEDFILES 2

start "a group left for a different file during its transfer counts a name gone meanwhile as gone, and keeps its linked name"
mk disk1 sh/p/a.txt
for n in b c; do ln /mnt/disk1/sh/p/a.txt "/mnt/disk1/sh/p/$n.txt"; done
mkdir -p /mnt/cache/sh/p
for n in a b c; do row 'move from secondary' f "sh/p/$n.txt"; done | list
standin rsync 's=${@: -2:1}; [ ! -f "$s" ] || { printf "newer edit\n" >/mnt/cache/sh/p/a.txt; rm -f /mnt/disk1/sh/p/c.txt; }'
run_moves
check "the primary's file keeps its content" "newer edit" "$(cat /mnt/cache/sh/p/a.txt)"
cache_is sh sh/p sh/p/a.txt sh/p/b.txt
holds disk1 sh sh/p sh/p/a.txt sh/p/b.txt
log_count 1 'Left where it is:'
counter PRIMARYCONFLICTFILES 2
counter VANISHEDFILES 1
counter MOVEDFILES 0

start "a name gone from the source during the copy is not brought back on the primary"
mk disk1 sh/p/a.txt
for n in b c; do ln /mnt/disk1/sh/p/a.txt "/mnt/disk1/sh/p/$n.txt"; done
for n in a b c; do row 'move from secondary' f "sh/p/$n.txt"; done | list
after_first_rsync 'rm /mnt/disk1/sh/p/c.txt'
run_moves
cache_is sh sh/p sh/p/a.txt sh/p/b.txt
holds disk1 sh sh/p
counter MOVEDFILES 2
counter VANISHEDFILES 1
counter NOTMOVEDFILES 0

start "a group whose first name goes before its copy is copied from the next"
mk disk1 sh/p/a.txt
ln /mnt/disk1/sh/p/a.txt /mnt/disk1/sh/p/b.txt
{ row 'move from secondary' f sh/p/a.txt; row 'move from secondary' f sh/p/b.txt; } | list
standin rsync 's=${@: -2:1}; [ "$s" != /mnt/disk1/sh/p/a.txt ] || rm -f "$s"'
run_moves
cache_is sh sh/p sh/p/b.txt
holds disk1 sh sh/p
counter MOVEDFILES 1
counter VANISHEDFILES 1
counter NOTMOVEDFILES 0

start "a moved file gone before its copy counts as gone, not as a failed move"
mk disk1 sh/p/f.txt
row 'move from secondary' f sh/p/f.txt | list
standin rsync 's=${@: -2:1}; [ ! -f "$s" ] || rm -f "$s"'
run_moves
cache_is sh sh/p
log_has 'Gone from the source during its turn: "/mnt/disk1/sh/p/f.txt"'
log_lacks 'its copy'
counter VANISHEDFILES 1
counter NOTMOVEDFILES 0

start "test mode counts a name gone before the transfer as gone, as a real run does" testmode yes
mk disk1 sh/p/a.txt sh/p/v.txt
{ row 'move from secondary' f sh/p/a.txt; row 'move from secondary' f sh/p/v.txt; } | list
rm /mnt/disk1/sh/p/v.txt
run_moves
holds disk1 sh sh/p sh/p/a.txt
log_has 'TEST MODE: Gone from the source before its turn: "/mnt/disk1/sh/p/v.txt"'
counter MOVEDFILES 1
counter MOVEDSIZE 2
counter VANISHEDFILES 1
counter NOTMOVEDFILES 0

for mode in no yes; do
    start "a hardlink group onto the primary$([ $mode = yes ] && echo ', in test mode,') waits for a later run when a name is no longer a hardlink of the others" \
        movefilesTool rsync testmode $mode
    mk disk1 sh/p/a.txt
    mkdir -p /mnt/disk1/sh/q
    ln /mnt/disk1/sh/p/a.txt /mnt/disk1/sh/q/b.txt
    { row 'move from secondary' f sh/p/a.txt; row 'move from secondary' f sh/q/b.txt; } | list
    # another writer replaces b, since the plan, with a different file of the same size
    printf 'y\n' >/mnt/disk1/sh/q/b.new
    touch -d '2020-01-01' /mnt/disk1/sh/q/b.new
    mv /mnt/disk1/sh/q/b.new /mnt/disk1/sh/q/b.txt
    run_moves
    cache_is
    holds disk1 sh sh/p sh/p/a.txt sh/q sh/q/b.txt
    check "the replaced name keeps its content" y "$(cat /mnt/disk1/sh/q/b.txt)"
    log_has '"/mnt/disk1/sh/q/b.txt" holds another file since this run'"'"'s plan, left for a later run: "/mnt/disk1/./sh/p/a.txt" "/mnt/disk1/./sh/q/b.txt"'
    counter MOVEDFILES 0
    counter NOTMOVEDFILES 0
    counter REPLACEDFILES 2
done

# whichever tool carries it, off the primary or onto it
for f in 'move from primary:rsync:cache:user0' 'move from secondary:move:disk1:cache'; do
    IFS=: read -r action tool from to <<<"$f"
    start "a hardlink group that $tool carries ($action) waits for a later run when a name is no longer a hardlink of the others" \
        movefilesTool "$tool"
    mk "$from" sh/p/a.txt
    ln "/mnt/$from/sh/p/a.txt" "/mnt/$from/sh/p/b.txt"
    { row "$action" f sh/p/a.txt; row "$action" f sh/p/b.txt; } | list
    printf 'y\n' >"/mnt/$from/sh/p/b.new"
    mv "/mnt/$from/sh/p/b.new" "/mnt/$from/sh/p/b.txt"
    run_moves
    holds "$to"
    holds "$from" sh sh/p sh/p/a.txt sh/p/b.txt
    content_is "/mnt/$from/sh/p/a.txt" x
    content_is "/mnt/$from/sh/p/b.txt" y
    log_has "\"/mnt/$from/sh/p/b.txt\" holds another file since this run's plan, left for a later run"
    counter REPLACEDFILES 2
done

# an ln that cannot make a hard link, as on an exFAT pool
no_links() { standin ln 'case " $* " in *" -T "*) echo "ln: failed to create hard link: Operation not permitted" >&2; exit 1 ;; esac'; }

start "a file from the secondary lands on a primary with no hard links (exFAT) by a rename, and no temporary copy stays"
mk disk1 sh/p/f.txt
row 'move from secondary' f sh/p/f.txt | list
no_links
run_moves
cache_is sh sh/p sh/p/f.txt
holds disk1 sh sh/p
counter MOVEDFILES 1
log_lacks 'Operation not permitted'

start "on a primary with no hard links, a different file written at the name just before the rename is kept"
mk disk1 sh/p/f.txt
row 'move from secondary' f sh/p/f.txt | list
no_links
standin mv 'case "$*" in *.ca.mover.tuning.*) printf "newer edit\n" >"${@: -1}" ;; esac'
run_moves
content_is /mnt/cache/sh/p/f.txt "newer edit"
cache_is sh sh/p sh/p/f.txt
holds disk1 sh sh/p sh/p/f.txt
counter PRIMARYCONFLICTFILES 1
counter MOVEDFILES 0

start "a hardlink group from the secondary lands as one file on the primary"
mk disk1 sh/p/a.txt
mkdir -p /mnt/disk1/sh/q
ln /mnt/disk1/sh/p/a.txt /mnt/disk1/sh/q/b.txt
setfattr -n user.k -v group /mnt/disk1/sh/p/a.txt
{ row 'move from secondary' f sh/p/a.txt; row 'move from secondary' f sh/q/b.txt; } | list
run_moves
cache_is sh sh/p sh/p/a.txt sh/q sh/q/b.txt
holds disk1 sh sh/p sh/q
one_file /mnt/cache/sh/p/a.txt /mnt/cache/sh/q/b.txt
check "the copy has the source's xattr" group "$(getfattr --absolute-names --only-values -n user.k /mnt/cache/sh/p/a.txt 2>&1)"
counter MOVEDFILES 2
counter MOVEDSIZE 2
if [ "${AGE_MOVER_DEBUG:-0}" = 2 ]; then
    dlog_has 'Rsync cmd: "rsync" "--archive" "--xattrs" "/mnt/disk1/sh/p/a.txt" "/mnt/cache/sh/p/.ca.mover.tuning.'
fi

start "a group with a name already on the primary links the missing name to it, as one file"
mk disk1 sh/p/a.txt
mkdir -p /mnt/disk1/sh/q /mnt/cache/sh/p
ln /mnt/disk1/sh/p/a.txt /mnt/disk1/sh/q/b.txt
cp -p /mnt/disk1/sh/p/a.txt /mnt/cache/sh/p/a.txt
{ row 'move from secondary' f sh/p/a.txt; row 'move from secondary' f sh/q/b.txt; } | list
run_moves
cache_is sh sh/p sh/p/a.txt sh/q sh/q/b.txt
holds disk1 sh sh/p sh/q
one_file /mnt/cache/sh/p/a.txt /mnt/cache/sh/q/b.txt
counter MOVEDFILES 2

start "a group with a name already on the primary keeps the name it links there on the source when that copy cannot take the xattrs"
mk disk1 sh/p/a.txt
mkdir -p /mnt/disk1/sh/q /mnt/cache/sh/p
ln /mnt/disk1/sh/p/a.txt /mnt/disk1/sh/q/b.txt
cp -p /mnt/disk1/sh/p/a.txt /mnt/cache/sh/p/a.txt
{ row 'move from secondary' f sh/p/a.txt; row 'move from secondary' f sh/q/b.txt; } | list
err='rsync: [receiver] rsync_xal_set: lsetxattr("/mnt/cache/sh/p/a.txt","user.k") failed: Operation not supported (95)'
standin rsync "case \"\${*: -1}\" in */.ca.mover.tuning.*) echo '$err' >&2; exit 23 ;; esac"
run_moves
cache_is sh sh/p sh/p/a.txt sh/q sh/q/b.txt
holds disk1 sh sh/p sh/p/a.txt sh/q sh/q/b.txt
log_has "$err"
counter MOVEDFILES 0

start "a hardlink group whose folders on the primary are on two filesystems gets a copy on each"
mk disk1 sh/p/a.txt
mkdir -p /mnt/disk1/sh/q /mnt/cache/sh/q
ln /mnt/disk1/sh/p/a.txt /mnt/disk1/sh/q/b.txt
{ row 'move from secondary' f sh/p/a.txt; row 'move from secondary' f sh/q/b.txt; } | list
standin stat '[ "$*" != "-L -c %d -- /mnt/cache/sh/q" ] || { echo 4242; exit; }'
run_moves
cache_is sh sh/p sh/p/a.txt sh/q sh/q/b.txt
holds disk1 sh sh/p sh/q
check "each name is its own file of 1 link" "1 1 two files" \
    "$(stat -c %h /mnt/cache/sh/p/a.txt /mnt/cache/sh/q/b.txt | paste -sd' ') $([ /mnt/cache/sh/p/a.txt -ef /mnt/cache/sh/q/b.txt ] || echo two files)"
counter MOVEDFILES 2

start "a move from secondary of a name changed on the source while copied puts no copy on the primary, and the next run takes it"
mk disk1 sh/p/f.txt
row 'move from secondary' f sh/p/f.txt | list
after_first_rsync "printf 'more\n' >>/mnt/disk1/sh/p/f.txt"
rm -f "$T/linked"
standin ln "case \" \$* \" in *' -T '*) echo linked >>'$T/linked' ;; esac"
run_moves
content_is /mnt/disk1/sh/p/f.txt x more
check "no copy was linked on the primary" "" "$(cat "$T/linked" 2>/dev/null)"
cache_is sh sh/p
log_has 'Changed while being copied, left for a later run: "/mnt/disk1/sh/p/f.txt"'
counter MOVEDFILES 0
counter NOTMOVEDFILES 1
row 'move from secondary' f sh/p/f.txt | list
run_moves
content_is /mnt/cache/sh/p/f.txt x more
counter MOVEDFILES 1

# the source changes during the second filesystem's copy: no source goes, and the copy linked before goes again
start "a group whose file changed during its second filesystem's copy stays whole on the secondary"
mk disk1 sh/p/a.txt
mkdir -p /mnt/disk1/sh/q /mnt/cache/sh/q
ln /mnt/disk1/sh/p/a.txt /mnt/disk1/sh/q/b.txt
{ row 'move from secondary' f sh/p/a.txt; row 'move from secondary' f sh/q/b.txt; } | list
standin stat '[ "$*" != "-L -c %d -- /mnt/cache/sh/q" ] || { echo 4242; exit; }'
# shellcheck disable=SC2016 # the stand-in expands its own $@
standin rsync 'case "${@: -1}" in /mnt/cache/sh/q/.ca.mover.tuning.*) printf "more\n" >>/mnt/disk1/sh/p/a.txt ;; esac'
run_moves
rm -f "$T/bin/rsync"
hash -r
cache_is sh sh/p sh/q
holds disk1 sh sh/p sh/p/a.txt sh/q sh/q/b.txt
content_is /mnt/disk1/sh/p/a.txt x more
log_has 'Changed while being copied, left for a later run: "/mnt/disk1/sh/p/a.txt"'
log_has 'Changed while being copied, left for a later run: "/mnt/disk1/sh/q/b.txt"'

# a write between the two sources' removal: a.txt's source went, so b.txt's copy, linked before, stays
start "a group's copy linked before its source changed stays when another name of the group left the source, and says so"
mk disk1 sh/p/a.txt
ln /mnt/disk1/sh/p/a.txt /mnt/disk1/sh/p/b.txt
{ row 'move from secondary' f sh/p/a.txt; row 'move from secondary' f sh/p/b.txt; } | list
standin rm 'case " $* " in *" /mnt/disk1/sh/p/a.txt "*) printf "more\n" >>/mnt/disk1/sh/p/b.txt ;; esac'
run_moves
cache_is sh sh/p sh/p/a.txt sh/p/b.txt
holds disk1 sh sh/p sh/p/b.txt
content_is /mnt/cache/sh/p/b.txt x
content_is /mnt/disk1/sh/p/b.txt x more
log_has 'Changed while being copied, and its outdated copy on the primary stays, as another name of its group left the source: the share shows "/mnt/cache/sh/p/b.txt" until you remove it; the newer file stays at "/mnt/disk1/sh/p/b.txt"'
log_has 'Still on the source after the move: "/mnt/disk1/sh/p/b.txt"'

# the in-use helper gives no answer (exit 2) for the copy on the primary, which filesInUse treats as in use
start "an outdated copy on the primary whose in-use check gave no answer stays, and says its check gave none"
mk disk1 sh/p/f.txt
row 'move from secondary' f sh/p/f.txt | list
changing_ln /mnt/disk1/sh/p/f.txt
for c in perl fuser; do standin "$c" 'case " $* " in *" /mnt/cache/"*) exit 2 ;; esac'; done
run_moves
rm -f "$T/bin/perl" "$T/bin/fuser"
hash -r
content_is /mnt/cache/sh/p/f.txt x
content_is /mnt/disk1/sh/p/f.txt x more
log_has 'A file could not be checked for use'
log_has 'Changed while being copied, and its outdated copy on the primary could not be checked for use: the share shows "/mnt/cache/sh/p/f.txt" until you remove it; the newer file stays at "/mnt/disk1/sh/p/f.txt"'
counter NOTMOVEDFILES 1

start "filesInUse says on each call whether its check gave an answer"
FILES_IN_USE_CMD=(bash -c 'exit 2' x)
filesInUse /mnt/cache/x
check "after no answer" yes "$FILE_IN_USE_UNCHECKED"
# shellcheck disable=SC2034 # read by filesInUse
FILES_IN_USE_CMD=(true)
filesInUse /mnt/cache/x
check "after an answer that follows no answer" no "$FILE_IN_USE_UNCHECKED"
unset FILES_IN_USE_CMD FILE_IN_USE_UNCHECKED FILE_IN_USE_FAILURE_LOGGED

# the stand-in changes the source between the check before the link and the link
start "a move from secondary of a name changed on the source as its copy is linked takes that copy off the primary again"
mk disk1 sh/p/f.txt
row 'move from secondary' f sh/p/f.txt | list
standin ln 'case " $* " in *" -T "*) printf "more\n" >>/mnt/disk1/sh/p/f.txt ;; esac'
run_moves
content_is /mnt/disk1/sh/p/f.txt x more
cache_is sh sh/p
log_has 'Changed while being copied, left for a later run: "/mnt/disk1/sh/p/f.txt"'
log_has 'Did not arrive: "/mnt/disk1/sh/p/f.txt"'
counter MOVEDFILES 0
counter NOTMOVEDFILES 1

start "a move from secondary keeps a copy written on the primary after its link, though its source changed too"
mk disk1 sh/p/f.txt
row 'move from secondary' f sh/p/f.txt | list
changing_ln /mnt/disk1/sh/p/f.txt written
run_moves
content_is /mnt/cache/sh/p/f.txt x written
content_is /mnt/disk1/sh/p/f.txt x more
log_lacks 'Changed while being copied'
counter MOVEDFILES 0
counter NOTMOVEDFILES 1

for inuse in no yes; do
    start "a move from secondary keeps a copy open on the primary though its source changed as it was linked, unless in-use files move ($inuse)" moveInUse "$inuse"
    mk disk1 sh/p/f.txt
    row 'move from secondary' f sh/p/f.txt | list
    changing_ln /mnt/disk1/sh/p/f.txt held
    run_moves
    kill "$(cat "$T/holder")" 2>/dev/null
    rm -f "$T/holder"
    content_is /mnt/disk1/sh/p/f.txt x more
    if [ "$inuse" = no ]; then
        content_is /mnt/cache/sh/p/f.txt x
        log_has 'Changed while being copied, and its outdated copy on the primary is in use: the share shows "/mnt/cache/sh/p/f.txt" until you remove it; the newer file stays at "/mnt/disk1/sh/p/f.txt"'
        log_lacks 'left for a later run'
    else
        cache_is sh sh/p
        log_has 'Changed while being copied, left for a later run: "/mnt/disk1/sh/p/f.txt"'
        log_lacks 'its outdated copy on the primary'
    fi
    counter MOVEDFILES 0
    counter NOTMOVEDFILES 1
done

# the file gains a name on the array as it is copied (an *arr import hardlinking it): every name stays there, and the
# copy goes from the primary unless in use
for inuse in no yes; do
    start "a move from secondary whose file gained a name during the copy leaves every name on the array (copy in use: $inuse)"
    mk disk1 sh/p/a.txt
    row 'move from secondary' f sh/p/a.txt | list
    standin rsync '[ -e /mnt/disk1/sh/p/c.txt ] || ln /mnt/disk1/sh/p/a.txt /mnt/disk1/sh/p/c.txt'
    [ "$inuse" = no ] || for c in perl fuser; do standin "$c" 'case " $* " in *" /mnt/cache/"*) exit 0 ;; esac'; done
    run_moves
    rm -f "$T/bin/perl" "$T/bin/fuser"
    hash -r
    holds disk1 sh sh/p sh/p/a.txt sh/p/c.txt
    check "sh/p/a.txt on the array has 2 links" 2 "$(stat -c %h /mnt/disk1/sh/p/a.txt 2>&1)"
    counter MOVEDFILES 0
    counter NOTMOVEDFILES 0
    counter LINKEDFILES 1
    log_has "Gained a name outside this run's plan during its move (2 names, 1 planned), left for a later run: \"/mnt/disk1/./sh/p/a.txt\""
    if [ "$inuse" = no ]; then
        cache_is sh sh/p
        log_lacks 'Changed while being copied'
    else
        cache_is sh sh/p sh/p/a.txt
        log_has 'Its copy "/mnt/cache/sh/p/a.txt" is in use, so it stays on the primary as a file apart from the one on "/mnt/disk1/"'
    fi
done

# a group's name renamed on the array once linked on the primary: that copy goes too, so the old name does not come back
start "a move from secondary whose group's name was renamed during the copy leaves no copy under the old name"
mk disk1 sh/p/a.txt
ln /mnt/disk1/sh/p/a.txt /mnt/disk1/sh/p/b.txt
for n in a b; do row 'move from secondary' f "sh/p/$n.txt"; done | list
# shellcheck disable=SC2016 # expanded by the stand-in
standin ln 'case "${@: -1}" in /mnt/cache/sh/p/b.txt) [ ! -e /mnt/disk1/sh/p/b.txt ] || mv /mnt/disk1/sh/p/b.txt /mnt/disk1/sh/p/c.txt ;; esac'
run_moves
holds disk1 sh sh/p sh/p/a.txt sh/p/c.txt
cache_is sh sh/p
counter LINKEDFILES 2
log_has "Gained a name outside this run's plan during its move (2 names, 1 planned), left for a later run: \"/mnt/disk1/./sh/p/a.txt\""

# a name gone from the array during the copy: its copy on the primary goes while the file keeps a name on the array
# (another of its group's, or a rename found by its inode), else stays, said
for change in group-deleted group-deleted-inuse renamed deleted; do
    start "a move from secondary whose name was $change during the copy leaves a copy of that name on the primary only if no name is left"
    mk disk1 sh/p/a.txt
    gone=a
    if [ "${change#group-deleted}" != "$change" ]; then
        gone=b
        ln /mnt/disk1/sh/p/a.txt /mnt/disk1/sh/p/b.txt
        for n in a b; do row 'move from secondary' f "sh/p/$n.txt"; done | list
    else
        row 'move from secondary' f sh/p/a.txt | list
    fi
    act="rm /mnt/disk1/sh/p/$gone.txt"
    [ "$change" != renamed ] || act="mv /mnt/disk1/sh/p/a.txt /mnt/disk1/sh/p/c.txt"
    # shellcheck disable=SC2016 # expanded by the stand-in
    standin ln 'case "${@: -1}" in /mnt/cache/sh/p/'"$gone"'.txt) [ ! -e /mnt/disk1/sh/p/'"$gone"'.txt ] || '"$act"' ;; esac'
    [ "$change" != group-deleted-inuse ] || for c in perl fuser; do standin "$c" 'case " $* " in *" /mnt/cache/"*) exit 0 ;; esac'; done
    run_moves
    rm -f "$T/bin/perl" "$T/bin/fuser"
    hash -r
    counter NOTMOVEDFILES 0
    case $change in
    group-deleted)
        cache_is sh sh/p sh/p/a.txt
        holds disk1 sh sh/p
        counter MOVEDFILES 1
        counter VANISHEDFILES 1
        log_has 'Gone from the source during its turn: "/mnt/disk1/sh/p/b.txt"'
        ;;
    group-deleted-inuse)
        cache_is sh sh/p sh/p/a.txt sh/p/b.txt
        holds disk1 sh sh/p
        log_has 'Gone from the source during its move, and its copy "/mnt/cache/sh/p/b.txt" is in use: remove it there, as the file keeps another name'
        ;;
    renamed)
        cache_is sh sh/p
        holds disk1 sh sh/p sh/p/c.txt
        counter MOVEDFILES 0
        counter VANISHEDFILES 1
        log_has 'Gone from the source during its turn: "/mnt/disk1/sh/p/a.txt"'
        ;;
    *)
        cache_is sh sh/p sh/p/a.txt
        holds disk1 sh sh/p
        counter MOVEDFILES 1
        log_has 'Gone from the source during its move: its copy "/mnt/cache/sh/p/a.txt" stays, so remove it there if that name was deleted or renamed: "/mnt/disk1/sh/p/a.txt"'
        ;;
    esac
done

# a name already on the primary from an earlier run that left the array during the copy: its copy stays, said
start "a move from secondary whose name already on the primary was deleted during the copy says its copy stays"
mk disk1 sh/p/a.txt
ln /mnt/disk1/sh/p/a.txt /mnt/disk1/sh/p/b.txt
mkdir -p /mnt/cache/sh/p
cp -p /mnt/disk1/sh/p/b.txt /mnt/cache/sh/p/b.txt
for n in a b; do row 'move from secondary' f "sh/p/$n.txt"; done | list
# shellcheck disable=SC2016 # expanded by the stand-in
standin ln 'case "${@: -1}" in /mnt/cache/sh/p/a.txt) rm -f /mnt/disk1/sh/p/b.txt ;; esac'
run_moves
cache_is sh sh/p sh/p/a.txt sh/p/b.txt
holds disk1 sh sh/p
log_has 'Gone from the source during its move: its copy "/mnt/cache/sh/p/b.txt" stays, so remove it there if that name was deleted or renamed: "/mnt/disk1/sh/p/b.txt"'

# a group's name gone before its own link gets no copy on the primary, so no line tells of one
start "a move from secondary whose group's name was deleted before its link tells of no copy"
mk disk1 sh/p/a.txt
ln /mnt/disk1/sh/p/a.txt /mnt/disk1/sh/p/b.txt
for n in a b; do row 'move from secondary' f "sh/p/$n.txt"; done | list
# shellcheck disable=SC2016 # expanded by the stand-in
standin ln 'case "${@: -1}" in /mnt/cache/sh/p/a.txt) rm -f /mnt/disk1/sh/p/b.txt ;; esac'
run_moves
cache_is sh sh/p sh/p/a.txt
holds disk1 sh sh/p
counter VANISHEDFILES 1
log_has 'Gone from the source during its turn: "/mnt/disk1/sh/p/b.txt"'
log_lacks 'its copy'

# a write once the copy was made, of the same size within the same second: the source stays and its copy goes again
start "a move from secondary whose file was rewritten in the second it was copied leaves it on the array"
mk disk1 sh/p/a.txt
touch -d '@1700000000.100000000' /mnt/disk1/sh/p/a.txt
row 'move from secondary' f sh/p/a.txt | list
after_first_rsync "printf 'y\n' >/mnt/disk1/sh/p/a.txt && touch -d '@1700000000.200000000' /mnt/disk1/sh/p/a.txt"
run_moves
content_is /mnt/disk1/sh/p/a.txt y
cache_is sh sh/p
log_has 'Changed while being copied, left for a later run: "/mnt/disk1/sh/p/a.txt"'

for mode in no yes; do
    start "a link group whose copies on the primary are separate files stays on the secondary, as linking them would replace one (testmode $mode)" testmode "$mode"
    mk disk1 sh/l/a.txt
    ln /mnt/disk1/sh/l/a.txt /mnt/disk1/sh/l/b.txt
    mkdir -p /mnt/cache/sh/l
    cp -p /mnt/disk1/sh/l/a.txt /mnt/cache/sh/l/a.txt
    cp -p /mnt/disk1/sh/l/a.txt /mnt/cache/sh/l/b.txt
    for n in a b; do row 'move from secondary' f "sh/l/$n.txt"; done | list
    run_moves
    holds disk1 sh sh/l sh/l/a.txt sh/l/b.txt
    check "the primary's copies stay separate" "1 1" "$(stat -c %h /mnt/cache/sh/l/a.txt /mnt/cache/sh/l/b.txt | paste -sd' ')"
    log_has 'Left where they are, as their copies on the primary are separate files, not hardlinks of one: "/mnt/disk1/./sh/l/a.txt" "/mnt/disk1/./sh/l/b.txt"'
    counter MOVEDFILES 0
    counter NOTMOVEDFILES 2
done

start "a link group whose copies on the primary are already one file leaves the secondary"
mk disk1 sh/l/a.txt
ln /mnt/disk1/sh/l/a.txt /mnt/disk1/sh/l/b.txt
mkdir -p /mnt/cache/sh/l
cp -p /mnt/disk1/sh/l/a.txt /mnt/cache/sh/l/a.txt
ln /mnt/cache/sh/l/a.txt /mnt/cache/sh/l/b.txt
for n in a b; do row 'move from secondary' f "sh/l/$n.txt"; done | list
run_moves
holds disk1 sh sh/l
one_file /mnt/cache/sh/l/a.txt /mnt/cache/sh/l/b.txt
log_lacks 'Left where they are'
counter MOVEDFILES 2

start "the folders a move makes on the primary take the source's mode, owner and date"
mk disk1 sh/p/q/f.txt
chown 99:100 /mnt/disk1/sh/p /mnt/disk1/sh/p/q
chmod 750 /mnt/disk1/sh/p/q
touch -d 2020-01-01 /mnt/disk1/sh/p/q /mnt/disk1/sh/p
want=$(stat -c '%a %u:%g %Y' /mnt/disk1/sh/p /mnt/disk1/sh/p/q)
row 'move from secondary' f sh/p/q/f.txt | list
run_moves
cache_is sh sh/p sh/p/q sh/p/q/f.txt
check "the folders' mode, owner and date" "$want" "$(stat -c '%a %u:%g %Y' /mnt/cache/sh/p /mnt/cache/sh/p/q)"

for tool in rsync move; do
    start "a dangling link at the name on the primary is kept ($tool)" movefilesTool "$tool"
    mk disk1 sh/p/f.txt
    mkdir -p /mnt/cache/sh/p
    ln -s /nowhere /mnt/cache/sh/p/f.txt
    row 'move from secondary' f sh/p/f.txt | list
    run_moves
    check "the link still points where it did" /nowhere "$(readlink /mnt/cache/sh/p/f.txt)"
    cache_is sh sh/p sh/p/f.txt
    holds disk1 sh sh/p sh/p/f.txt
    log_has 'Left where it is: "/mnt/disk1/sh/p/f.txt" differs from what is already at "/mnt/cache/sh/p/f.txt"'
    counter PRIMARYCONFLICTFILES 1
done

# Unraid's move skips a file whose target exists, so test mode must not count it, nor its folder as emptied; onto the
# primary, test_prefer.sh
for mode in no yes; do
    start "Unraid's move (move from primary$([ $mode = yes ] && echo ', test mode')) leaves a file whose copy is already at the target" \
        movefilesTool move cleanFolders yes testmode $mode
    mk cache sh/p/f.txt
    mkdir -p /mnt/user0/sh/p
    cp -a /mnt/cache/sh/p/f.txt /mnt/user0/sh/p/f.txt
    row 'move from primary' f sh/p/f.txt | list
    run_moves
    holds cache sh sh/p sh/p/f.txt
    log_lacks "empty folder: /mnt/cache/sh/p"
    if [ $mode = yes ]; then
        log_has "TEST MODE: Would stay on the source, as Unraid's move does not replace \"/mnt/user0/sh/p/f.txt\": \"/mnt/cache/sh/p/f.txt\""
    else
        log_has "Still on the source after the move: \"/mnt/cache/sh/p/f.txt\""
    fi
    counter MOVEDFILES 0
    counter NOTMOVEDFILES 1
done

start "folders whose mode, owner or date cannot be set leave the file moved, with the error counted and in a notice" notify errorsOnly
mk disk1 sh/p/f.txt
row 'move from secondary' f sh/p/f.txt | list
standin rsync "case \"\$*\" in *--dirs*) echo 'rsync: [generator] rsync_xal_set: lsetxattr(\"/mnt/cache/sh/p\",\"user.k\") failed: Operation not supported (95)' >&2; exit 23 ;; esac"
run_moves
cache_is sh sh/p sh/p/f.txt
holds disk1 sh sh/p
log_has 'rsync: [generator] rsync_xal_set: lsetxattr("/mnt/cache/sh/p","user.k") failed: Operation not supported (95)'
counter MOVEDFILES 1
counter TOOLERRORFILES 1
ELAPSED_TIME=' 1 sec' reportTotals
notices "$(notice_text warning '1 files and 0 folders (2B) moved or synchronized in 1 sec. 1 problem: 1 files and 0 folders moved or synchronized, but rsync reported errors.' \
    '• 1 files and 0 folders moved or synchronized, but rsync reported errors' '' "$DETAILS")"

start "a source that cannot be removed after its copy stays, with the error in the log and in a notice" notify errorsOnly
mk disk1 sh/p/f.txt
row 'move from secondary' f sh/p/f.txt | list
standin rm "case \"\$*\" in */mnt/disk1/*) echo \"rm: cannot remove '/mnt/disk1/sh/p/f.txt': Read-only file system\" >&2; exit 1 ;; esac"
run_moves
cache_is sh sh/p sh/p/f.txt
holds disk1 sh sh/p sh/p/f.txt
log_has "rm: cannot remove '/mnt/disk1/sh/p/f.txt': Read-only file system"
log_has 'Still on the source after the move: "/mnt/disk1/sh/p/f.txt"'
counter MOVEDFILES 0
counter NOTMOVEDFILES 1
ELAPSED_TIME=' 1 sec' reportTotals
notices "$(notice_text warning 'No files moved or synchronized in 1 sec. 1 files not moved. 1 problem: 1 files and 0 folders (2B) could not be moved or synchronized.' \
    '• 1 files and 0 folders (2B) could not be moved or synchronized' '' "$DETAILS")"

start "a temporary name that cannot be removed is in the log"
mk disk1 sh/p/f.txt
row 'move from secondary' f sh/p/f.txt | list
standin rm "case \"\$*\" in *.ca.mover.tuning.*) echo 'rm: cannot remove the temporary name: Read-only file system' >&2; exit 1 ;; esac"
run_moves
check "one temporary name is left" 1 "$(find /mnt/cache/sh/p -name '.ca.mover.tuning.*' | wc -l)"
log_has 'rm: cannot remove the temporary name: Read-only file system'
counter MOVEDFILES 1

# Unraid's move takes its own way, and its stand-in refuses to copy onto the source
for tool in rsync move; do
    start "a move from secondary with $tool through a folder on the primary that is a link to the source leaves the file where it is" movefilesTool "$tool"
    mk disk1 sh/p/f.txt
    ln -s /mnt/disk1/sh /mnt/cache/sh
    row 'move from secondary' f sh/p/f.txt | list
    run_moves
    holds disk1 sh sh/p sh/p/f.txt
    check "the folder on the primary is still the link" /mnt/disk1/sh "$(readlink /mnt/cache/sh)"
    if [ "$tool" = move ]; then
        log_lacks 'which the mover does not follow'
        log_has 'Still on the source after the move: "/mnt/disk1/sh/p/f.txt"'
    else
        log_has 'Left where it is, as the primary holds a file or a link at "/mnt/cache/sh", where the mover needs a folder: "/mnt/disk1/sh/p/f.txt"'
    fi
    counter MOVEDFILES 0
done

start "test mode names a file a move from secondary leaves for a link on its way on the primary, and keeps its folder" testmode yes \
    cleanFolders yes
mk disk1 sh/p/f.txt
ln -s /mnt/disk1/sh /mnt/cache/sh
row 'move from secondary' f sh/p/f.txt | list
run_moves
holds disk1 sh sh/p sh/p/f.txt
log_has 'TEST MODE: Left where it is, as the primary holds a file or a link at "/mnt/cache/sh", where the mover needs a folder: "/mnt/disk1/sh/p/f.txt"'
log_lacks 'Would delete'
counter MOVEDFILES 0

for mode in no yes; do
    start "a file row onto the primary$([ $mode = yes ] && echo ', in test mode,') keeps a file at a folder's place on its way" \
        movefilesTool rsync testmode $mode cleanFolders yes
    mk disk1 sh/p/f.txt
    mkdir -p /mnt/cache/sh
    printf 'keep\n' >/mnt/cache/sh/p
    row 'move from secondary' f sh/p/f.txt | list
    run_moves
    holds disk1 sh sh/p sh/p/f.txt
    check "the primary's file keeps its content" keep "$(cat /mnt/cache/sh/p)"
    log_has "$([ $mode = yes ] && echo 'TEST MODE: ')Left where it is, as the primary holds a file or a link at \"/mnt/cache/sh/p\", where the mover needs a folder: \"/mnt/disk1/sh/p/f.txt\""
    log_lacks 'Would delete'
    log_lacks 'mkdir'
    counter MOVEDFILES 0
    [ $mode = yes ] || counter NOTMOVEDFILES 1
done

for mode in no yes; do
    start "a file row onto the primary$([ $mode = yes ] && echo ', in test mode,') keeps a file an earlier row puts on its way" \
        movefilesTool rsync testmode $mode
    mk disk1 sh/p/q
    mk disk2 sh/p
    { row 'move from secondary' f sh/p; row 'move from secondary' f sh/p/q; } | list
    run_moves
    holds disk1 sh sh/p sh/p/q
    log_has "$([ $mode = yes ] && echo 'TEST MODE: ')Left where it is, as the primary holds a file or a link at \"/mnt/cache/sh/p\", where the mover needs a folder: \"/mnt/disk1/sh/p/q\""
    counter MOVEDFILES 1
done

# the stand-in changes the group's file after the check that let a.txt go, before its removal
start "a link group changed after one name left the source keeps its copy on the primary as it was copied, and the changed name stays"
mk other sh/x/a.txt
ln /mnt/other/sh/x/a.txt /mnt/other/sh/x/b.txt
{ row 'move unattended to primary' f sh/x/a.txt; row 'move unattended to primary' f sh/x/b.txt; } | list
standin rm 'case " $* " in *" /mnt/other/sh/x/a.txt "*) printf "more\n" >>/mnt/other/sh/x/b.txt ;; esac'
run_moves
holds other sh sh/x sh/x/b.txt
content_is /mnt/other/sh/x/b.txt x more
cache_is sh sh/x sh/x/a.txt sh/x/b.txt
content_is /mnt/cache/sh/x/a.txt x
content_is /mnt/cache/sh/x/b.txt x
counter MOVEDFILES 1
counter NOTMOVEDFILES 1
counter TOOLERRORFILES 0

start "a link group with a name its source could not remove keeps that name, and the next run takes it"
mk other sh/x/a.txt
ln /mnt/other/sh/x/a.txt /mnt/other/sh/x/b.txt
{ row 'move unattended to primary' f sh/x/a.txt; row 'move unattended to primary' f sh/x/b.txt; } | list
standin rm 'case " $* " in *" /mnt/other/sh/x/b.txt "*) echo "rm: cannot remove: Operation not permitted" >&2; exit 1 ;; esac'
run_moves
holds other sh sh/x sh/x/b.txt
cache_is sh sh/x sh/x/a.txt sh/x/b.txt
one_file /mnt/cache/sh/x/a.txt /mnt/cache/sh/x/b.txt
log_has 'Still on the source after the move: "/mnt/other/sh/x/b.txt"'
counter MOVEDFILES 1
counter NOTMOVEDFILES 1
counter TOOLERRORFILES 0
rm -f "$T/bin/rm"
hash -r
row 'move unattended to primary' f sh/x/b.txt | list
run_moves
check "b.txt is gone from the source" no "$([ -e /mnt/other/sh/x/b.txt ] && echo yes || echo no)"
cache_is sh sh/x sh/x/a.txt sh/x/b.txt
one_file /mnt/cache/sh/x/a.txt /mnt/cache/sh/x/b.txt
# one more over the first run's
counter MOVEDFILES 2

# b.txt's link fails, as on a pool that filled after the copy; a source removed would leave b.txt to move later on its own
err="ln: failed to create hard link '/mnt/cache/sh/x/b.txt': No space left on device"
start "a link group with a name that cannot be linked on the primary keeps every source, though another name's copy is there"
mk disk1 sh/x/a.txt
ln /mnt/disk1/sh/x/a.txt /mnt/disk1/sh/x/b.txt
mkdir -p /mnt/cache/sh/x
cp -p /mnt/disk1/sh/x/a.txt /mnt/cache/sh/x/a.txt
{ row 'move from secondary' f sh/x/a.txt; row 'move from secondary' f sh/x/b.txt; } | list
standin ln "case \"\${*: -1}\" in */b.txt) echo \"$err\" >&2; exit 1 ;; esac"
run_moves
holds disk1 sh sh/x sh/x/a.txt sh/x/b.txt
check "the secondary keeps the group" 2 "$(stat -c %h /mnt/disk1/sh/x/a.txt)"
cache_is sh sh/x sh/x/a.txt
log_has "$err"
log_has 'Still on the source after the move: "/mnt/disk1/sh/x/a.txt"'
log_has 'Did not arrive: "/mnt/disk1/sh/x/b.txt"'
counter MOVEDFILES 0
counter NOTMOVEDFILES 2

start "a link group from unattended storage with a name that cannot be linked on the primary keeps every source"
mk other sh/x/a.txt
ln /mnt/other/sh/x/a.txt /mnt/other/sh/x/b.txt
{ row 'move unattended to primary' f sh/x/a.txt; row 'move unattended to primary' f sh/x/b.txt; } | list
standin ln "case \"\${*: -1}\" in */b.txt) echo \"$err\" >&2; exit 1 ;; esac"
run_moves
holds other sh sh/x sh/x/a.txt sh/x/b.txt
check "the unattended storage keeps the group" 2 "$(stat -c %h /mnt/other/sh/x/a.txt)"
cache_is sh sh/x sh/x/a.txt
log_has "$err"
log_has 'Still on the source after the move: "/mnt/other/sh/x/a.txt"'
log_has 'Did not arrive: "/mnt/other/sh/x/b.txt"'
counter MOVEDFILES 0
counter NOTMOVEDFILES 2

start "a move whose outdated copy cannot be taken off the primary after its source changed keeps its source"
mk other sh/x/f.txt
row 'move unattended to primary' f sh/x/f.txt | list
changing_ln /mnt/other/sh/x/f.txt
err="rm: cannot remove '/mnt/cache/sh/x/f.txt': Read-only file system"
standin rm "case \" \$* \" in *' /mnt/cache/sh/x/f.txt '*) echo \"$err\" >&2; exit 1 ;; esac"
run_moves
content_is /mnt/cache/sh/x/f.txt x
content_is /mnt/other/sh/x/f.txt x more
log_has "$err"
log_has 'Changed while being copied, and its outdated copy on the primary could not be removed: the share shows "/mnt/cache/sh/x/f.txt" until you remove it; the newer file stays at "/mnt/other/sh/x/f.txt"'
log_lacks 'Changed while being copied, left for a later run'
log_has 'Still on the source after the move: "/mnt/other/sh/x/f.txt"'
counter MOVEDFILES 0
counter NOTMOVEDFILES 1

# a link's own size is its target's length, and touch -h sets its date: here both match the source's
start "a move from secondary keeps a link at the name on the primary whose own size and date match the source"
mkdir -p /mnt/disk1/sh/p /mnt/cache/sh/p
printf '%019d' 0 >/mnt/disk1/sh/p/f.txt
printf 'other\n' >/mnt/cache/sh/o.txt
ln -s /mnt/cache/sh/o.txt /mnt/cache/sh/p/f.txt
touch -h -r /mnt/disk1/sh/p/f.txt /mnt/cache/sh/p/f.txt
check "the link's own size and date are the source's" "$(stat -c '%s %Y' /mnt/disk1/sh/p/f.txt)" "$(stat -c '%s %Y' /mnt/cache/sh/p/f.txt)"
row 'move from secondary' f sh/p/f.txt | list
run_moves
holds disk1 sh sh/p sh/p/f.txt
check "the link stays" /mnt/cache/sh/o.txt "$(readlink /mnt/cache/sh/p/f.txt)"
check "its target keeps its content" other "$(cat /mnt/cache/sh/o.txt)"
log_has 'Left where it is: "/mnt/disk1/sh/p/f.txt" differs from what is already at "/mnt/cache/sh/p/f.txt"'
counter MOVEDFILES 0

# each step that fails leaves the file on the source, no temporary name on the primary, and its error in the log
for step in stat copy temp 'link and rename'; do
    start "a failed $step leaves the file on the source"
    mk disk1 sh/p/f.txt
    row 'move from secondary' f sh/p/f.txt | list
    case $step in
    stat) err="stat: cannot statx '/mnt/cache/sh/p': Input/output error"
        standin stat "[ \"\$*\" != '-L -c %d -- /mnt/cache/sh/p' ] || { echo \"$err\" >&2; exit 1; }" ;;
    copy) err='rsync: [receiver] write failed: No space left on device (28)'
        standin rsync "case \"\$*\" in *.ca.mover.tuning.*) echo '$err' >&2; exit 11 ;; esac" ;;
    temp) err="mktemp: failed to create file via template '/mnt/cache/sh/p/.ca.mover.tuning.XXXXXX': Read-only file system"
        standin mktemp "case \"\$*\" in *.ca.mover.tuning.*) echo \"$err\" >&2; exit 1 ;; esac" ;;
    link*) err="ln: failed to create hard link '/mnt/cache/sh/p/f.txt': Invalid cross-device link"
        standin ln "case \"\$*\" in *.ca.mover.tuning.*) echo \"$err\" >&2; exit 1 ;; esac"
        standin mv "case \"\$*\" in *.ca.mover.tuning.*) echo 'mv: cannot move: Input/output error' >&2; exit 1 ;; esac" ;;
    esac
    run_moves
    holds disk1 sh sh/p sh/p/f.txt
    cache_is sh sh/p
    log_has "$err"
    case $step in link*) log_has 'mv: cannot move: Input/output error' ;; esac
    log_has 'Did not arrive: "/mnt/disk1/sh/p/f.txt"'
    counter MOVEDFILES 0
    counter NOTMOVEDFILES 1
done

# the plugin's stop also signals the hook, which ignores it
for who in plugin run; do
    start "a stop ($who) before the copy onto the primary is linked leaves no temporary name there"
    mk disk1 sh/p/f.txt
    chown 99:100 /mnt/disk1/sh /mnt/disk1/sh/p
    chmod 755 /mnt/disk1/sh
    chmod 750 /mnt/disk1/sh/p
    row 'move from secondary' f sh/p/f.txt | list
    if [ "$who" = plugin ]; then after_first_rsync "trap '' TERM; $(stop_hook plugin)"; else after_first_rsync "$(stop_hook run)"; fi
    run_moves 'processTheMoves did not return'
    if [ "$who" = plugin ]; then
        for _ in $(seq 100); do grep -qs 'mover: stopped' "$T/stop.out" && break; sleep 0.1; done
        check "the plugin's stop ended" 1 "$(grep -cs 'mover: stopped' "$T/stop.out")"
        rm -f "$T/stop.out"
    fi
    holds disk1 sh sh/p sh/p/f.txt
    cache_is sh sh/p
    check "the folders it made have their source folder's mode and owner" "755 99:100 750 99:100" \
        "$(stat -c '%a %u:%g' /mnt/cache/sh /mnt/cache/sh/p | paste -sd' ')"
    # the copy watcher rewrites the progress rows every 5 s while it runs
    rm -f "$T/mover.ini"
    sleep 6
    check "no progress rows written after the run" no "$([ -e "$T/mover.ini" ] && echo yes || echo no)"
done

# the copy has to end between the signal and the run's turn on a CPU: the run gets the idle class, and a busy loop its CPU.
# Three tries, as the run can still come first. After 10 s the guard ends the watcher, which is all a hung run still waits for
for try in 1 2 3; do
    start "a stop of the run as its copy onto the primary ends lets the run end, try $try"
    mk disk1 sh/p/f.txt
    row 'move from secondary' f sh/p/f.txt | list
    rm -f "$T/waited"
    after_first_rsync "$(stop_hook run "( for _ in {1..100}; do sleep 0.1; kill -0 \$p 2>/dev/null || exit; done; : >'$T/waited'; pkill -P \$p ) </dev/null >/dev/null 2>&1 &
cpu=\$(awk '/^Cpus_allowed_list/ { sub(/[-,].*/, \"\", \$2); print \$2 }' /proc/\$p/status)
chrt --idle -p 0 \$p && taskset -pc \$cpu \$p >/dev/null
timeout 1 taskset -c \$cpu bash -c 'while :; do :; done' </dev/null >/dev/null 2>&1 &
sleep 0.2")"
    run_moves 'processTheMoves did not return'
    check "the run ended by itself" yes "$([ -e "$T/waited" ] && echo no || echo yes)"
    holds disk1 sh sh/p sh/p/f.txt
    cache_is sh sh/p
done

start "a stop right after the temporary name is made leaves none"
mk disk1 sh/p/f.txt
row 'move from secondary' f sh/p/f.txt | list
standin mktemp "n=\$($(PATH=${PATH#"$T/bin:"} command -v mktemp) \"\$@\") || exit
p=\$PPID; while [ \"\$(cut -d' ' -f4 /proc/\$p/stat)\" != $$ ]; do p=\$(cut -d' ' -f4 /proc/\$p/stat); done
kill -TERM \$p; echo \"\$n\"; exit"
run_moves 'processTheMoves did not return'
holds disk1 sh sh/p sh/p/f.txt
cache_is sh sh/p

start "a folder row, move from secondary with rsync, keeps a file at its place on the primary, one at a folder's on its way, and a link there" movefilesTool rsync
mkdir -p /mnt/disk1/sh/a/e /mnt/disk1/sh/b/e /mnt/disk1/sh/c/e /mnt/cache/sh/a
printf 'keep\n' >/mnt/cache/sh/a/e
printf 'keep\n' >/mnt/cache/sh/b
ln -s /mnt/disk1/sh/c /mnt/cache/sh/c
{ row 'move from secondary' d sh/a/e; row 'move from secondary' d sh/b/e; row 'move from secondary' d sh/c/e; } | list
run_moves
content_is /mnt/cache/sh/a/e keep
content_is /mnt/cache/sh/b keep
check "the link stays" /mnt/disk1/sh/c "$(readlink /mnt/cache/sh/c)"
cache_is sh sh/a sh/a/e sh/b sh/c
holds disk1 sh sh/a sh/a/e sh/b sh/b/e sh/c sh/c/e
for f in a/e:a/e b/e:b c/e:c; do
    log_has "Left where it is, as the primary holds a file or a link at \"/mnt/cache/sh/${f#*:}\", where the mover needs a folder: \"/mnt/disk1/sh/${f%:*}\""
done
dlog_lacks 'Rsync cmd'

# the planner's real find, on a temporary copy beside names close to its form: a shorter one, and a folder
planner() {
    mkdir -p "$T/shares"
    printf 'shareUseCache="yes"\nshareCachePool="cache"\n' >"$T/shares/sh.cfg"
    # shellcheck disable=SC2034 # read by createFilteredFilelist
    ( CFGPATH=$T/shares FILTERED_FILELIST=$T/filtered; createFilteredFilelist ) >/dev/null 2>&1
    check "the list's names" "$1" "$(awk -F'|' 'NR > 1 { print $13 }' "$T/filtered" | LC_ALL=C sort | paste -sd' ')"
    check "no list of temporary copies left" no "$([ -e "$T/filtered.stale" ] && echo yes || echo no)"
}
for mode in no yes; do
    does=removes
    [ "$mode" = no ] || does="in test mode names"
    start "the planner $does a temporary copy an earlier run left on the primary, and lists the rest" movingThreshold 0 freeingThreshold 0 testmode $mode
    mk cache sh/p/f.txt sh/p/.ca.mover.tuning.Ab12C
    printf 'part\n' >/mnt/cache/sh/p/.ca.mover.tuning.Ab12Cd
    mkdir /mnt/cache/sh/p/.ca.mover.tuning.Xy34Zw
    planner "/mnt/cache/sh/p/.ca.mover.tuning.Ab12C /mnt/cache/sh/p/.ca.mover.tuning.Xy34Zw /mnt/cache/sh/p/f.txt"
    if [ "$mode" = no ]; then
        cache_is sh sh/p sh/p/f.txt sh/p/.ca.mover.tuning.Ab12C sh/p/.ca.mover.tuning.Xy34Zw
        log_has 'Removed "/mnt/cache/sh/p/.ca.mover.tuning.Ab12Cd", a temporary copy an earlier run left'
    else
        cache_is sh sh/p sh/p/f.txt sh/p/.ca.mover.tuning.Ab12C sh/p/.ca.mover.tuning.Ab12Cd sh/p/.ca.mover.tuning.Xy34Zw
        log_has 'TEST MODE: Would remove "/mnt/cache/sh/p/.ca.mover.tuning.Ab12Cd", a temporary copy an earlier run left'
    fi
done

for sync in no yes; do
    start "Rebalance moves a cache:no share's file on a pool to the array, which has no folder of the share yet (Synchronize $sync)" \
        rebalanceShares yes synchronizeCache $sync
    mk cache sh/f.txt
    planned 'shareUseCache="no"\nshareCachePool=""' "move unattended to primary|/mnt/cache|/mnt/user0|sh/f.txt"
    content_is /mnt/user0/sh/f.txt x
    holds cache sh
done

start "Rebalance moves a pool file of a cache:no share whose settings kept a pool name to the array, and leaves its array files" \
    rebalanceShares yes
mk cache sh/f.txt
mk disk1 sh/a.txt
planned 'shareUseCache="no"\nshareCachePool="cache"' "move unattended to primary|/mnt/cache|/mnt/user0|sh/f.txt"
content_is /mnt/user0/sh/f.txt x
holds disk1 sh sh/a.txt

start "Rebalance moves a cache:no share's file on the secondary pool its settings kept to the array" rebalanceShares yes
mk other sh/f.txt
planned 'shareUseCache="no"\nshareCachePool=""\nshareCachePool2="other"' "move unattended to primary|/mnt/other|/mnt/user0|sh/f.txt"
content_is /mnt/user0/sh/f.txt x
holds other sh

start "Rebalance moves a cache:only share's file on the secondary pool its settings kept to its pool" rebalanceShares yes
mkdir -p /mnt/cache/sh
mk other sh/f.txt
planned 'shareUseCache="only"\nshareCachePool="cache"\nshareCachePool2="other"' "move unattended to primary|/mnt/other|/mnt/cache|sh/f.txt"
content_is /mnt/cache/sh/f.txt x
holds other sh

start "Rebalance leaves a share's folder on a mount that is not a pool, such as an Unassigned Devices one" rebalanceShares yes
mk cache sh/g.txt
mk other2 sh/f.txt
planned 'shareUseCache="no"\nshareCachePool=""' "move unattended to primary|/mnt/cache|/mnt/user0|sh/g.txt"
content_is /mnt/user0/sh/g.txt x
holds other2 sh sh/f.txt

start "Rebalance moves a cache:only share's file on an array disk to its pool" rebalanceShares yes
mkdir -p /mnt/cache/sh
mk disk1 sh/f.txt
planned 'shareUseCache="only"\nshareCachePool="cache"' "move unattended to primary|/mnt/disk1|/mnt/cache|sh/f.txt"
content_is /mnt/cache/sh/f.txt x
holds disk1 sh

start "Rebalance moves a cache:only share's file on an array disk to its pool, making the share's folder there, owned as on the disk" \
    rebalanceShares yes
mk disk1 sh/f.txt
chown 99:100 /mnt/disk1/sh && chmod 777 /mnt/disk1/sh
planned 'shareUseCache="only"\nshareCachePool="cache"' "move unattended to primary|/mnt/disk1|/mnt/cache|sh/f.txt"
content_is /mnt/cache/sh/f.txt x
holds disk1 sh
check "the folder's owner and mode" "99:100 777" "$(stat -c '%u:%g %a' /mnt/cache/sh)"
plan_log_has 'Created "/mnt/cache/sh" for the files that come to it'

start "a cache:only share with no folder on its pool nor on other storage is skipped, with Rebalance on" rebalanceShares yes
planned 'shareUseCache="only"\nshareCachePool="cache"' ""
holds cache
plan_log_has '"/mnt/cache/sh" does not exist. Is the share still used?'
notices ""

start "Rebalance moves a cache:yes share's file on another pool to the array, its own pool holding no folder of the share, and makes none there" \
    rebalanceShares yes
mk other sh/f.txt
planned 'shareUseCache="yes"\nshareCachePool="cache"' "move unattended to secondary|/mnt/other|/mnt/user0|sh/f.txt"
content_is /mnt/user0/sh/f.txt x
holds other sh
holds cache

start "Rebalance moves a cache:no share's file to an array that refuses links" rebalanceShares yes
mk cache sh/f.txt
# an ln that refuses every name on the array
# shellcheck disable=SC2016 # the stand-in expands its own $@
printf '#!/bin/bash\ncase ${@: -1} in /mnt/user0/*) echo "ln: Operation not permitted" >&2; exit 1 ;; esac\nexec %q "$@"\n' \
    "$(PATH=${PATH#"$T/bin:"} command -v ln)" >"$T/bin/ln" && chmod +x "$T/bin/ln" && hash -r
planned 'shareUseCache="no"\nshareCachePool=""' "move unattended to primary|/mnt/cache|/mnt/user0|sh/f.txt"
content_is /mnt/user0/sh/f.txt x
holds cache sh

none_notice='warning|/mnt/none, a folder in RAM, is not empty: before a reboot, move its files back to their shares, keeping both copies of a file already there'
start "a file in /mnt/none gives a notice"
mkdir -p /mnt/none/sh && printf 'x\n' >/mnt/none/sh/f.txt
warnRamFolder
notices "$none_notice"
log_has 'Mover Tuning found /mnt/none, a folder in RAM, not a disk or pool: anything in it is lost at the next reboot. Earlier versions of Mover Tuning moved files of cache:no shares there when rebalancing: move them back to their shares now.'
for c in empty gone mounted; do
    start "/mnt/none $c gives no notice"
    case $c in
    empty) mkdir /mnt/none ;;
    mounted)
        mkdir -p /mnt/none/sh && printf 'x\n' >/mnt/none/sh/f.txt
        echo /mnt/none >>"$T/mounts"
        ;;
    esac
    warnRamFolder
    notices ""
done

# a cache:prefer share's find walks only the secondary, so the move itself clears the folders it lands in
start "a move onto the primary removes the temporary copies, of a file and of a link, an earlier run left in its folder, and nothing else"
mk disk1 sh/p/f.txt sh/p/g.txt sh/q/h.txt
mk cache sh/o.txt sh/p/.ca.mover.tuning.Ab12C
printf 'part\n' >/mnt/cache/sh/p/.ca.mover.tuning.Ab12Cd
ln -s /mnt/cache/sh/o.txt /mnt/cache/sh/p/.ca.mover.tuning.Xy34Zw
mkdir /mnt/cache/sh/p/.ca.mover.tuning.Fo12Ld
{
    row 'move from secondary' f sh/p/f.txt && row 'move from secondary' f sh/p/g.txt &&
        row 'move from secondary' f sh/q/h.txt
} | list
run_moves
cache_is sh sh/o.txt sh/p sh/p/f.txt sh/p/g.txt sh/p/.ca.mover.tuning.Ab12C sh/p/.ca.mover.tuning.Fo12Ld sh/q sh/q/h.txt
check "the link's target keeps its content" x "$(cat /mnt/cache/sh/o.txt)"
log_count 2 'a temporary copy an earlier run left'
log_has 'Removed "/mnt/cache/sh/p/.ca.mover.tuning.Ab12Cd", a temporary copy an earlier run left'
log_has 'Removed "/mnt/cache/sh/p/.ca.mover.tuning.Xy34Zw", a temporary copy an earlier run left'
counter MOVEDFILES 3

start "a move onto the primary whose file is already there removes a temporary copy an earlier run left beside it"
mk disk1 sh/p/f.txt
mkdir -p /mnt/cache/sh/p
cp -p /mnt/disk1/sh/p/f.txt /mnt/cache/sh/p/f.txt
ln /mnt/cache/sh/p/f.txt /mnt/cache/sh/p/.ca.mover.tuning.Ab12Cd
row 'move from secondary' f sh/p/f.txt | list
run_moves
cache_is sh sh/p sh/p/f.txt
check "the source is gone" no "$([ -e /mnt/disk1/sh/p/f.txt ] && echo yes || echo no)"
log_has 'Removed "/mnt/cache/sh/p/.ca.mover.tuning.Ab12Cd", a temporary copy an earlier run left'
counter MOVEDFILES 1

# chown's refusal, as on an exFAT pool for an owner other than its mount's
refusing_chown() { standin chown 'echo "chown: changing ownership of ${@: -1}: Operation not permitted" >&2; exit 1'; }

start "a move onto the primary gives the matching copy already there the source's owner and mode, then removes the source"
mk disk1 sh/p/f.txt
mkdir -p /mnt/cache/sh/p
cp -p /mnt/disk1/sh/p/f.txt /mnt/cache/sh/p/f.txt
chown 99:100 /mnt/disk1/sh/p/f.txt
chmod 600 /mnt/disk1/sh/p/f.txt
chmod 644 /mnt/cache/sh/p/f.txt
row 'move from secondary' f sh/p/f.txt | list
run_moves
check "the primary's copy has the source's owner and mode" "99:100 600" "$(stat -c '%u:%g %a' /mnt/cache/sh/p/f.txt 2>&1)"
holds disk1 sh sh/p
counter MOVEDFILES 1

start "a move onto the primary gives the matching copy already there the source's xattrs, then removes the source"
mk disk1 sh/p/f.txt
mkdir -p /mnt/cache/sh/p
cp -p /mnt/disk1/sh/p/f.txt /mnt/cache/sh/p/f.txt
setfattr -n user.k -v new /mnt/disk1/sh/p/f.txt
setfattr -n user.old -v x /mnt/cache/sh/p/f.txt
row 'move from secondary' f sh/p/f.txt | list
run_moves
check "the primary's copy has the source's xattrs" 'user.k="new"' \
    "$(getfattr -d --absolute-names /mnt/cache/sh/p/f.txt 2>&1 | grep -v '^# file: ' | grep .)"
cache_is sh sh/p sh/p/f.txt
holds disk1 sh sh/p
counter MOVEDFILES 1

start "a move onto the primary whose file is already there gives its folder the source folder's mode, xattrs and date, as rsync --relative"
mk disk1 sh/p/f.txt
mkdir -p /mnt/cache/sh/p
cp -p /mnt/disk1/sh/p/f.txt /mnt/cache/sh/p/f.txt
setfattr -n user.k -v folder /mnt/disk1/sh/p
chmod 700 /mnt/disk1/sh/p
chmod 755 /mnt/cache/sh/p
touch -d @1700000000 /mnt/disk1/sh/p
row 'move from secondary' f sh/p/f.txt | list
run_moves
check "the primary's folder has the source folder's mode" 700 "$(stat -c %a /mnt/cache/sh/p 2>&1)"
check "the primary's folder has the source folder's xattr" folder "$(getfattr --absolute-names --only-values -n user.k /mnt/cache/sh/p 2>&1)"
check "the primary's folder has the source folder's date" 1700000000 "$(stat -c %Y /mnt/cache/sh/p 2>&1)"
cache_is sh sh/p sh/p/f.txt
holds disk1 sh sh/p
counter MOVEDFILES 1

start "a move onto the primary keeps the source when the matching copy there cannot take its xattrs"
mk disk1 sh/p/f.txt
mkdir -p /mnt/cache/sh/p
cp -p /mnt/disk1/sh/p/f.txt /mnt/cache/sh/p/f.txt
row 'move from secondary' f sh/p/f.txt | list
err='rsync: [receiver] rsync_xal_set: lsetxattr("/mnt/cache/sh/p/f.txt","user.k") failed: Operation not supported (95)'
standin rsync "case \"\${*: -1}\" in */.ca.mover.tuning.*) echo '$err' >&2; exit 23 ;; esac"
run_moves
cache_is sh sh/p sh/p/f.txt
holds disk1 sh sh/p sh/p/f.txt
log_has "$err"
counter MOVEDFILES 0

start "a move onto the primary keeps the source when the matching copy there cannot be linked to take its xattrs, as at a link limit"
mk disk1 sh/p/f.txt
mkdir -p /mnt/cache/sh/p
cp -p /mnt/disk1/sh/p/f.txt /mnt/cache/sh/p/f.txt
setfattr -n user.k -v new /mnt/disk1/sh/p/f.txt
row 'move from secondary' f sh/p/f.txt | list
err='ln: failed to create hard link: Too many links'
standin ln "case \" \$* \" in *\" -T \"*) echo '$err' >&2; exit 1 ;; esac"
run_moves
cache_is sh sh/p sh/p/f.txt
holds disk1 sh sh/p sh/p/f.txt
log_has "$err"
counter MOVEDFILES 0
counter NOTMOVEDFILES 1

start "a matching copy on the primary that changes before it takes the source's attributes stays, as does the source"
mk disk1 sh/p/f.txt
mkdir -p /mnt/cache/sh/p
cp -p /mnt/disk1/sh/p/f.txt /mnt/cache/sh/p/f.txt
row 'move from secondary' f sh/p/f.txt | list
standin rsync 'case "${@: -1}" in */.ca.mover.tuning.*) printf "written\n" >>/mnt/cache/sh/p/f.txt ;; esac'
run_moves
content_is /mnt/cache/sh/p/f.txt x written
cache_is sh sh/p sh/p/f.txt
holds disk1 sh sh/p sh/p/f.txt
counter MOVEDFILES 0

start "a move onto a primary with no hard links keeps the source when the matching copy there cannot take its owner"
mk disk1 sh/p/f.txt
mkdir -p /mnt/cache/sh/p
cp -p /mnt/disk1/sh/p/f.txt /mnt/cache/sh/p/f.txt
chown 99:100 /mnt/disk1/sh/p/f.txt
row 'move from secondary' f sh/p/f.txt | list
no_links
refusing_chown
run_moves
cache_is sh sh/p sh/p/f.txt
holds disk1 sh sh/p sh/p/f.txt
log_has 'chown: changing ownership of /mnt/cache/sh/p/f.txt: Operation not permitted'
counter MOVEDFILES 0
counter NOTMOVEDFILES 1

start "a folder made on the primary whose owner it refuses still takes its file, as with rsync"
mk disk1 sh/p/f.txt
row 'move from secondary' f sh/p/f.txt | list
refusing_chown
run_moves
cache_is sh sh/p sh/p/f.txt
holds disk1 sh sh/p
log_has 'chown: changing ownership of /mnt/cache/sh/p: Operation not permitted'
counter MOVEDFILES 1

start "a folder made on the primary whose mode it refuses still takes its file, as with rsync"
mk disk1 sh/p/f.txt
row 'move from secondary' f sh/p/f.txt | list
standin chmod 'case "${@: -1}" in /mnt/cache/*)
    echo "chmod: changing permissions of ${@: -1}: Operation not permitted" >&2; exit 1 ;; esac'
run_moves
cache_is sh sh/p sh/p/f.txt
holds disk1 sh sh/p
log_has 'chmod: changing permissions of /mnt/cache/sh/p: Operation not permitted'
counter MOVEDFILES 1

# the stand-in's helper renames itself, or copyPids would hold it as the copy; its sleep must not hold logged's pipe open
start "a stop of the run alone while a pause holds its copy onto the primary ends the run at once"
mk disk1 sh/p/f.txt
row 'move from secondary' f sh/p/f.txt | list
standin rsync "case \"\$*\" in *.ca.mover.tuning.*) echo \$\$ >'$T/copy.pid'; p=\$PPID
    while [ \"\$(cut -d' ' -f4 /proc/\$p/stat)\" != $$ ]; do p=\$(cut -d' ' -f4 /proc/\$p/stat); done
    echo $$ >'$PAUSEFILE'
    ( printf helper >/proc/self/comm; until grep -qF 'Paused: the copy waits for Resume' '$MOVER_LOG'; do [ \$SECONDS -lt 15 ] || exit; sleep 0.1; done; kill -TERM \$p ) </dev/null >/dev/null 2>&1 &
    until [ -e '$T/released' ] || [ \$SECONDS -ge 30 ]; do sleep 0.1 2>/dev/null; done ;; esac"
# lifts the pause and marks that it did, so a run that waits for its copy still ends; the kill below leaves its sleep,
# which must not hold a pipe
rm -f "$T/released" "$T/copy.pid"
( sleep 15; : >"$T/released"; rm -f "$PAUSEFILE" ) </dev/null >/dev/null 2>&1 &
watchdog=$!
run_moves 'processTheMoves did not return'
check "the run ended before the pause was lifted" no "$([ -e "$T/released" ] && echo yes || echo no)"
# gone, or a zombie: the container's PID 1 never reaps an orphan
copy=$(cat "$T/copy.pid" 2>/dev/null)
s=$(ps -o stat= -p "$copy" 2>/dev/null)
check "the stop ended the paused copy" yes "$([ -n "$copy" ] && { [ -z "$s" ] || [ "${s:0:1}" = Z ]; } && echo yes || echo no)"
kill "$watchdog" 2>/dev/null
wait "$watchdog" 2>/dev/null
rm -f "$PAUSEFILE"
holds disk1 sh sh/p sh/p/f.txt
cache_is sh sh/p

finish
