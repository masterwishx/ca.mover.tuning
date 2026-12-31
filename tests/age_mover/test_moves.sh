#!/bin/bash
# What processTheMoves does today with the planner's rows: where the names land, the counters and the log lines.
. "$(dirname "$0")/lib.sh"
# getMoverSettings reads Unraid's /boot/config/ident.cfg: a mount at /boot (Unraid's flash drive) refuses
if ! awk '$5 ~ "^/boot(/|$)" { exit 1 }' /proc/self/mountinfo; then
    echo "test_moves.sh writes /boot/config and /boot is a mount here: start it with tests/age_mover/run.sh" >&2
    exit 2
fi
mkdir -p /boot/config
printf '%s\n' 'NAME="Tower"' 'timeZone="UTC"' >/boot/config/ident.cfg

# Unraid 6.12's place, and the one before it
for at in /usr/local/bin /usr/local/sbin; do
    begin "Unraid's move in $at (move)" movefilesTool move
    mk cache sh/a.txt
    row 'move from primary' f sh/a.txt | list
    mv /usr/libexec/unraid/move "$at/move"
    # shellcheck source=/dev/null
    UNRAID_MOVE=$(. "$PLUGIN/cfg.sh" && echo "$UNRAID_MOVE")
    run_moves
    mv "$at/move" /usr/libexec/unraid/move
    UNRAID_MOVE=/usr/libexec/unraid/move
    array_is sh sh/a.txt
    cache_is sh
    counter MOVEDFILES 1
done

for tool in rsync move; do
    begin "names with space, |, \$, quotes, a backslash and Unicode ($tool)" movefilesTool "$tool"
    names=('sh/o/a b.txt' 'sh/o/p|ipe.txt' 'sh/o/trail|' 'sh/o/$HOME.txt' "sh/o/q\"uote's.txt" 'sh/o/back\slash.txt' 'sh/o/ünï.txt')
    mk cache "${names[@]}"
    for n in "${names[@]}"; do row 'move from primary' f "$n"; done | list
    run_moves
    array_is sh sh/o "${names[@]}"
    cache_is sh sh/o
    counter MOVEDFILES 7
    counter REMAINING_CACHE_FILES 0
    counter MOVEDSIZE 14
    check "debug blocks written only with AGE_MOVER_DEBUG=2" "$([ "${AGE_MOVER_DEBUG:-0}" = 2 ] && echo yes || echo no)" \
        "$(grep -qF Debugging "$MOVER_DEBUG_LOG" && echo yes || echo no)"
    log_has 'Moving "/mnt/cache/./sh/o/trail|"  to  "/mnt/user0/"'
    log_has "Moving \"/mnt/cache/./sh/o/q\\\"uote's.txt\"  to  \"/mnt/user0/\""
    log_has 'Moving "/mnt/cache/./sh/o/back\\slash.txt"  to  "/mnt/user0/"'

    begin "hardlink group, every name listed ($tool)" movefilesTool "$tool"
    mk cache sh/h/a.txt
    ln /mnt/cache/sh/h/a.txt /mnt/cache/sh/h/b.txt
    { row 'move from primary' f sh/h/a.txt; row 'move from primary' f sh/h/b.txt; } | list
    run_moves
    array_is sh sh/h sh/h/a.txt sh/h/b.txt
    links 2 sh/h/b.txt
    counter MOVEDFILES 2
    counter MOVEDSIZE 2
    counter REMAINING_CACHE_SIZE 0
    log_count 1 'Moving "/mnt/cache/./sh/h/a.txt" "/mnt/cache/./sh/h/b.txt"  to  "/mnt/user0/" (preserving hardlinks)'

    begin "hardlink group across shares, both moved ($tool)" movefilesTool "$tool"
    mk cache sh1/h/a.txt sh2/k/z.txt
    ln /mnt/cache/sh1/h/a.txt /mnt/cache/sh2/k/b.txt
    { row 'move from primary' f sh1/h/a.txt; row 'move from primary' f sh2/k/b.txt; } | list
    run_moves
    array_is sh1 sh1/h sh1/h/a.txt sh2 sh2/k sh2/k/b.txt
    links 2 sh2/k/b.txt
    cache_is sh1 sh1/h sh2 sh2/k sh2/k/z.txt
    counter MOVEDFILES 2
    counter MOVEDSIZE 2
    log_count 1 'Moving "/mnt/cache/./sh1/h/a.txt" "/mnt/cache/./sh2/k/b.txt"  to  "/mnt/user0/" (preserving hardlinks)'

    begin "folder rows: empty, and one that gained a file after planning ($tool)" movefilesTool "$tool"
    mkdir -p /mnt/cache/sh/e/sub
    mk cache sh/g/new.txt
    { row 'move from primary' d sh/e/sub; row 'move from primary' d sh/g; } | list
    run_moves
    array_is sh sh/e sh/e/sub sh/g
    cache_is sh sh/g sh/g/new.txt
    counter MOVEDFOLDERS 2
    counter REMAINING_CACHE_FOLDERS 0
    log_has 'Deleted empty moved folder: /mnt/cache/sh/e'
    log_has 'Not deleting folder: contains 1 file(s), 0 subfolder(s): /mnt/cache/sh/g'

    begin "test mode ($tool)" movefilesTool "$tool" testmode yes synchronizeCache yes
    mk cache sh/t/f.txt sh/t/s.txt
    mkdir -p /mnt/cache/sh/t/e
    { row 'move from primary' f sh/t/f.txt; row 'move from primary' d sh/t/e; row 'sync from primary' f sh/t/s.txt; } | list
    run_moves
    array_is
    cache_is sh sh/t sh/t/e sh/t/f.txt sh/t/s.txt
    # what its notice reports as would be moved/synced
    counter MOVEDFILES 2
    counter MOVEDFOLDERS 1
    counter MOVEDSIZE 4
    log_has "$([ "$tool" = move ] && echo 'TEST MODE: Would move using Unraid move utility' || echo 'TEST MODE: Would Move using rsync utility')"
    # Unraid's move would take the folder itself, so only rsync's would be left for the walk; the synced file keeps the
    # parent either way
    if [ "$tool" = move ]; then
        log_lacks 'TEST MODE: Would delete moved empty folder'
    else
        log_has 'TEST MODE: Would delete moved empty folder: /mnt/cache/sh/t/e'
    fi
    log_has 'Not deleting folder: contains 1 file(s), 0 subfolder(s): /mnt/cache/sh/t'
    log_lacks 'Set last sync date'

    begin "move from secondary ($tool)" movefilesTool "$tool"
    mk disk1 sh/p/f.txt
    row 'move from secondary' f sh/p/f.txt | list
    run_moves
    cache_is sh sh/p sh/p/f.txt
    holds disk1 sh sh/p
    log_has 'Moving "/mnt/disk1/./sh/p/f.txt"  to  "/mnt/cache/"'
    log_has '0 files remaining from array to caches'

    begin "test mode counts an unattended file it would move to the primary ($tool)" movefilesTool "$tool" testmode yes
    mk other sh/x/f.txt
    row 'move unattended to primary' f sh/x/f.txt | list
    run_moves
    holds other sh sh/x sh/x/f.txt
    check "nothing on the primary" no "$([ -e /mnt/cache/sh/x/f.txt ] && echo yes || echo no)"
    array_is
    counter MOVEDFILES 1
    counter VANISHEDFILES 0
    counter NOTMOVEDFILES 0
    log_lacks 'Gone from the source before its turn'

    # Unraid's move leaves a file on a pool its share does not use: a misplaced row goes to rsync whatever the tool
    for to in primary secondary; do
        begin "an unattended file moved to the $to ($tool)" movefilesTool "$tool"
        mk other sh/x/f.txt
        row "move unattended to $to" f sh/x/f.txt | list
        run_moves
        holds other sh sh/x
        if [ "$to" = primary ]; then cache_is sh sh/x sh/x/f.txt; array_is; else cache_is; array_is sh sh/x sh/x/f.txt; fi
        counter MOVEDFILES 1
        counter NOTMOVEDFILES 0
        log_lacks 'Did not arrive'
    done

    # a pool-to-pool share's misplaced file on an array disk: the share shows the copy on its Secondary pool
    begin "a misplaced file moves onto a Secondary pool ($tool)" movefilesTool "$tool"
    mk disk1 sh/x/f.txt
    mkdir -p /mnt/other2
    ROW_FROM=/mnt/disk1 ROW_TO=/mnt/other2 row 'move unattended to secondary' f sh/x/f.txt | list
    run_moves
    holds disk1 sh sh/x
    holds other2 sh sh/x sh/x/f.txt
    counter MOVEDFILES 1

    begin "a misplaced file is left beside a different file on a Secondary pool, and Notify errors only hears of it ($tool)" \
        movefilesTool "$tool" notify errorsOnly
    mk disk1 sh/x/f.txt
    mkdir -p /mnt/other2/sh/x && printf 'shown\n' >/mnt/other2/sh/x/f.txt
    ROW_FROM=/mnt/disk1 ROW_TO=/mnt/other2 row 'move unattended to secondary' f sh/x/f.txt | list
    run_moves
    content_is /mnt/other2/sh/x/f.txt shown
    content_is /mnt/disk1/sh/x/f.txt x
    log_has 'Left where it is: "/mnt/disk1/sh/x/f.txt" differs from what is already at "/mnt/other2/sh/x/f.txt", which the share shows; remove the copy you do not want'
    counter SECONDARYCONFLICTFILES 1
    counter PRIMARYCONFLICTFILES 0
    counter MOVEDFILES 0
    ELAPSED_TIME=' 1 sec' reportTotals
    notices "$(notice_text warning 'No files moved or synchronized in 1 sec. 1 files not moved. 1 problem: 1 files not moved to Secondary: something else is in their place there.' \
        '• 1 files not moved to Secondary: something else is in their place there' \
        '' "$DETAILS")"
    log_has '1 files were not moved to the secondary storage: something else is already in their place there, and the share shows that. If Mover Tuning logs its actions, its log shows what is in the way, for up to 100 names a run.'

    begin "a misplaced link group whose copies on a Secondary pool are separate files stays ($tool)" movefilesTool "$tool"
    mk disk1 sh/l/a.txt
    ln /mnt/disk1/sh/l/a.txt /mnt/disk1/sh/l/b.txt
    mkdir -p /mnt/other2/sh/l
    cp -p /mnt/disk1/sh/l/a.txt /mnt/other2/sh/l/a.txt
    cp -p /mnt/disk1/sh/l/a.txt /mnt/other2/sh/l/b.txt
    for n in a b; do ROW_FROM=/mnt/disk1 ROW_TO=/mnt/other2 row 'move unattended to secondary' f "sh/l/$n.txt"; done | list
    run_moves
    holds disk1 sh sh/l sh/l/a.txt sh/l/b.txt
    check "the Secondary pool's copies stay separate" "1 1" "$(stat -c %h /mnt/other2/sh/l/a.txt /mnt/other2/sh/l/b.txt | paste -sd' ')"
    log_has 'Left where they are, as their copies on the secondary are separate files, not hardlinks of one: "/mnt/disk1/./sh/l/a.txt" "/mnt/disk1/./sh/l/b.txt"'
    counter NOTMOVEDFILES 2

    begin "a misplaced file is left when its Secondary pool holds a file where its folder goes ($tool)" movefilesTool "$tool"
    mk disk1 sh/x/f.txt
    mkdir -p /mnt/other2/sh && printf 'shown\n' >/mnt/other2/sh/x
    ROW_FROM=/mnt/disk1 ROW_TO=/mnt/other2 row 'move unattended to secondary' f sh/x/f.txt | list
    run_moves
    content_is /mnt/other2/sh/x shown
    content_is /mnt/disk1/sh/x/f.txt x
    log_has 'Left where it is, as the secondary holds a file or a link at "/mnt/other2/sh/x", where the mover needs a folder: "/mnt/disk1/sh/x/f.txt"'
    counter MOVEDFILES 0

    begin "an unattended folder moved to the primary ($tool)" movefilesTool "$tool"
    mkdir -p /mnt/other/sh/e
    row 'move unattended to primary' d sh/e | list
    run_moves
    # Unraid's move removes the folder; after rsync, the empty-folder pass does
    holds other sh
    cache_is sh sh/e
    array_is
    counter MOVEDFOLDERS 1

    begin "test mode counts an unattended folder it would move to the primary ($tool)" movefilesTool "$tool" testmode yes
    mkdir -p /mnt/other/sh/e
    row 'move unattended to primary' d sh/e | list
    run_moves
    holds other sh sh/e
    cache_is
    array_is
    counter MOVEDFOLDERS 1
    counter VANISHEDFOLDERS 0
    counter NOTMOVEDFOLDERS 0
    log_lacks 'Gone from the source before its turn'

    for mode in no yes; do
        begin "of two array disks' different files at one path, one moves and the other is left (testmode $mode, $tool)" movefilesTool "$tool" testmode "$mode"
        mk disk1 sh/p/f.txt
        touch -d @1700000000 /mnt/disk1/sh/p/f.txt
        r1=$(row 'move from secondary' f sh/p/f.txt)
        mkdir -p /mnt/disk2/sh/p && printf 'longer\n' >/mnt/disk2/sh/p/f.txt
        { echo "$r1"; row 'move from secondary' f sh/p/f.txt; } | list
        run_moves
        counter MOVEDFILES 1
        counter PRIMARYCONFLICTFILES 1
        counter NOTMOVEDFILES 0
        content_is /mnt/disk2/sh/p/f.txt longer
        if [ "$mode" = yes ]; then
            cache_is
            content_is /mnt/disk1/sh/p/f.txt x
        else
            content_is /mnt/cache/sh/p/f.txt x
            check "disk1's file left its disk" no "$([ -e /mnt/disk1/sh/p/f.txt ] && echo yes || echo no)"
        fi

        begin "of two array disks' copies of one file at one path, the second moves as the first (testmode $mode, $tool)" movefilesTool "$tool" testmode "$mode"
        mk disk1 sh/p/f.txt
        r1=$(row 'move from secondary' f sh/p/f.txt '' '' 1700000000)
        mk disk2 sh/p/f.txt
        touch -d @1700000000 /mnt/disk1/sh/p/f.txt /mnt/disk2/sh/p/f.txt
        { echo "$r1"; row 'move from secondary' f sh/p/f.txt; } | list
        run_moves
        if [ "$mode" = no ]; then holds disk2 sh sh/p; else holds disk2 sh sh/p sh/p/f.txt; fi
        counter PRIMARYCONFLICTFILES 0
        counter MOVEDFILES 2
        counter NOTMOVEDFILES 0

        begin "a move from the array that fills the primary leaves a different unattended file where it is (testmode $mode, $tool)" movefilesTool "$tool" testmode "$mode"
        mk disk1 sh/p/f.txt
        mkdir -p /mnt/other/sh/p && printf 'longer\n' >/mnt/other/sh/p/f.txt
        { row 'move from secondary' f sh/p/f.txt; row 'move unattended to primary' f sh/p/f.txt; } | list
        run_moves
        holds other sh sh/p sh/p/f.txt
        array_is
        log_has 'Left where it is: "/mnt/other/sh/p/f.txt" differs from what is already at "/mnt/cache/sh/p/f.txt"'
        if [ "$mode" = no ]; then
            content_is /mnt/cache/sh/p/f.txt x
            holds disk1 sh sh/p
        else
            cache_is
            holds disk1 sh sh/p sh/p/f.txt
        fi
        counter MOVEDFILES 1
        counter PRIMARYCONFLICTFILES 1
    done

    begin "a different file on the primary is replaced by no move from the secondary ($tool)" movefilesTool "$tool"
    mk disk1 sh/p/f.txt sh/p/g.txt
    { row 'move from secondary' f sh/p/f.txt; row 'move from secondary' f sh/p/g.txt; } | list
    mkdir -p /mnt/cache/sh/p
    # f.txt: the size of its copy on the secondary, another date
    printf 'y\n' >/mnt/cache/sh/p/f.txt
    touch -d @1700000000 /mnt/cache/sh/p/f.txt
    printf 'newer edit\n' >/mnt/cache/sh/p/g.txt
    run_moves
    content_is /mnt/cache/sh/p/f.txt "y"
    content_is /mnt/cache/sh/p/g.txt "newer edit"
    holds disk1 sh sh/p sh/p/f.txt sh/p/g.txt
    log_has 'Left where it is: "/mnt/disk1/sh/p/f.txt" differs from what is already at "/mnt/cache/sh/p/f.txt", which the share shows; remove the copy you do not want'
    log_count 2 'Left where it is:'
    counter PRIMARYCONFLICTFILES 2
    counter NOTMOVEDFILES 0
    counter REMAINING_ARRAY_FILES 0

    begin "a different file on the primary is replaced by no move from unattended storage, nor holds the sync date ($tool)" movefilesTool "$tool" synchronizeCache yes
    mk other sh/y/f.txt
    mk cache sh/s.txt
    { row 'move unattended to primary' f sh/y/f.txt; row 'sync from primary' f sh/s.txt; } | list
    mkdir -p /mnt/cache/sh/y
    printf 'newer edit\n' >/mnt/cache/sh/y/f.txt
    run_moves
    content_is /mnt/cache/sh/y/f.txt "newer edit"
    holds other sh sh/y sh/y/f.txt
    array_is sh sh/s.txt
    log_has 'Left where it is: "/mnt/other/sh/y/f.txt" differs from what is already at "/mnt/cache/sh/y/f.txt", which the share shows; remove the copy you do not want'
    counter PRIMARYCONFLICTFILES 1
    counter NOTMOVEDFILES 0
    counter REMAINING_UNATTENDED_FILES 0
    log_has "Set last sync date in $T/cfg: 1767323045 = 2026-01-02T030405"
done

begin "a copy on the primary the same as the secondary's lets its move finish, and a folder row is never held for its folder there"
mk disk1 sh/p/f.txt
mkdir -p /mnt/disk1/sh/e /mnt/cache/sh/p /mnt/cache/sh/e
cp -a /mnt/disk1/sh/p/f.txt /mnt/cache/sh/p/f.txt
touch -d 2020-01-01 /mnt/cache/sh/e
{ row 'move from secondary' f sh/p/f.txt; row 'move from secondary' d sh/e; } | list
e_mtime=$(stat -c %Y /mnt/disk1/sh/e)
run_moves
check "the secondary's copy is gone" no "$([ -e /mnt/disk1/sh/p/f.txt ] && echo yes || echo no)"
log_has 'Moving "/mnt/disk1/./sh/e"'
check "the primary's folder has the source folder's date" "$e_mtime" "$(stat -c %Y /mnt/cache/sh/e 2>&1)"
log_lacks 'Left where it is'
counter PRIMARYCONFLICTFILES 0
counter NOTMOVEDFILES 0

# bash read drops a | that ends the row, which would skip the check on a name like a|
for n in a.txt 'a|'; do
    begin "hardlink group with a name not listed, $n"
    mk cache "sh/h/$n" sh/k/z.txt
    ln "/mnt/cache/sh/h/$n" /mnt/cache/sh/k/b.txt
    row 'move from primary' f "sh/h/$n" | list
    run_moves
    array_is
    cache_is sh sh/h "sh/h/$n" sh/k sh/k/b.txt sh/k/z.txt
    counter NOTMOVEDFILES 1
    counter NOTMOVEDSIZE 2
    counter REMAINING_CACHE_SIZE 2
    log_has "Expected 2 files, got 1. Not moving \"/mnt/cache/./sh/h/$n\"  to prevent breaking hardlinks"
done

begin "hardlink group across shares, planned differently"
mk cache sh1/h/a.txt
mkdir -p /mnt/cache/sh2/k
ln /mnt/cache/sh1/h/a.txt /mnt/cache/sh2/k/b.txt
{ row 'move from primary' f sh1/h/a.txt; row 'keep on primary' f sh2/k/b.txt; } | list
run_moves
array_is
counter NOTMOVEDFILES 1
log_has 'Expected 2 files, got 1. Not moving "/mnt/cache/./sh1/h/a.txt"'

# a name linked or renamed after planning (a cross-seed hardlinking a library file mid-run) is not in the plan:
# moving the planned names alone would copy the file across disks and leave that name behind as a second copy
for tool in rsync move; do
    begin "a file hardlinked after planning is left for a later run ($tool)" movefilesTool "$tool" synchronizeCache yes
    mk cache sh/h/a.txt sh/k/z.txt
    { row 'move from primary' f sh/h/a.txt; row 'sync from primary' f sh/k/z.txt; } | list
    ln /mnt/cache/sh/h/a.txt /mnt/cache/sh/k/b.txt
    run_moves
    array_is sh sh/k sh/k/z.txt
    cache_is sh sh/h sh/h/a.txt sh/k sh/k/b.txt sh/k/z.txt
    check "sh/h/a.txt on the cache has 2 links" 2 "$(stat -c %h /mnt/cache/sh/h/a.txt 2>&1)"
    counter MOVEDFILES 1
    counter NOTMOVEDFILES 0
    counter LINKEDFILES 1
    log_has "Has names outside this run's plan (2 names, 1 planned), left for a later run: \"/mnt/cache/./sh/h/a.txt\""
    log_has "1 files have names outside this run's plan and stay on the source until a later run"
    # a move from primary left in place was not synced either, so the sync date waits though z.txt synced
    log_lacks 'Set last sync date'

    begin "a hardlink group that gained a name after planning is left whole ($tool)" movefilesTool "$tool"
    mk cache sh/h/a.txt
    ln /mnt/cache/sh/h/a.txt /mnt/cache/sh/h/b.txt
    { row 'move from primary' f sh/h/a.txt; row 'move from primary' f sh/h/b.txt; } | list
    ln /mnt/cache/sh/h/a.txt /mnt/cache/sh/h/c.txt
    run_moves
    array_is
    cache_is sh sh/h sh/h/a.txt sh/h/b.txt sh/h/c.txt
    check "sh/h/a.txt on the cache has 3 links" 3 "$(stat -c %h /mnt/cache/sh/h/a.txt 2>&1)"
    counter MOVEDFILES 0
    counter NOTMOVEDFILES 0
    counter LINKEDFILES 2
    log_has "Has names outside this run's plan (3 names, 2 planned), left for a later run:"

    # the first planned name is gone (the names still present are counted instead), or holds another file
    for change in renamed replaced 'renamed, with a new file at its name,'; do
        begin "a hardlink group whose first planned name was $change after planning is left whole ($tool)" movefilesTool "$tool"
        mk cache sh/h/a.txt
        ln /mnt/cache/sh/h/a.txt /mnt/cache/sh/h/b.txt
        { row 'move from primary' f sh/h/a.txt; row 'move from primary' f sh/h/b.txt; } | list
        case "$change" in
        renamed) mv /mnt/cache/sh/h/a.txt /mnt/cache/sh/h/c.txt ;;
        replaced)
            rm /mnt/cache/sh/h/a.txt
            ln /mnt/cache/sh/h/b.txt /mnt/cache/sh/h/c.txt
            ;;
        *)
            mv /mnt/cache/sh/h/a.txt /mnt/cache/sh/h/c.txt
            printf 'new\n' >/mnt/cache/sh/h/a.txt
            ;;
        esac
        run_moves
        array_is
        check "sh/h/b.txt on the cache has 2 links" 2 "$(stat -c %h /mnt/cache/sh/h/b.txt 2>&1)"
        counter MOVEDFILES 0
        if [ "$change" = replaced ] || [ "$change" = renamed ]; then
            cache_is sh sh/h sh/h/b.txt sh/h/c.txt
            counter LINKEDFILES 2
            log_has "Has names outside this run's plan (2 names, 1 planned), left for a later run:"
        else
            cache_is sh sh/h sh/h/a.txt sh/h/b.txt sh/h/c.txt
            counter REPLACEDFILES 2
            log_has '"/mnt/cache/sh/h/a.txt" holds another file since this run'"'"'s plan, left for a later run:'
        fi
    done

    begin "a file on the array hardlinked after planning is left for a later run ($tool)" movefilesTool "$tool"
    mk disk1 sh/p/f.txt
    row 'move from secondary' f sh/p/f.txt | list
    ln /mnt/disk1/sh/p/f.txt /mnt/disk1/sh/p/g.txt
    run_moves
    cache_is
    holds disk1 sh sh/p sh/p/f.txt sh/p/g.txt
    counter MOVEDFILES 0
    counter LINKEDFILES 1
    log_has "Has names outside this run's plan (2 names, 1 planned), left for a later run: \"/mnt/disk1/./sh/p/f.txt\""

    begin "the skipped file moves with all its names on the next run ($tool)" movefilesTool "$tool"
    mk cache sh/h/a.txt
    row 'move from primary' f sh/h/a.txt | list
    mkdir -p /mnt/cache/sh/k
    ln /mnt/cache/sh/h/a.txt /mnt/cache/sh/k/b.txt
    run_moves
    array_is
    { row 'move from primary' f sh/h/a.txt; row 'move from primary' f sh/k/b.txt; } | list
    run_moves
    array_is sh sh/h sh/h/a.txt sh/k sh/k/b.txt
    links 2 sh/k/b.txt
    check "nothing of the file is left on the cache" 0 "$(find /mnt/cache -type f | wc -l)"
    log_has 'Moving "/mnt/cache/./sh/h/a.txt" "/mnt/cache/./sh/k/b.txt"  to  "/mnt/user0/" (preserving hardlinks)'

    begin "a sync row whose file gained a hardlink after planning still syncs ($tool)" movefilesTool "$tool" synchronizeCache yes
    mk cache sh/h/a.txt
    row 'sync from primary' f sh/h/a.txt | list
    mkdir -p /mnt/cache/sh/k
    ln /mnt/cache/sh/h/a.txt /mnt/cache/sh/k/b.txt
    run_moves
    array_is sh sh/h sh/h/a.txt
    check "the cache keeps both names of the synced file" 2 "$(stat -c %h /mnt/cache/sh/h/a.txt 2>&1)"
    log_lacks "outside this run's plan"

    begin "a hardlink group that lost a name after planning still moves together ($tool)" movefilesTool "$tool"
    mk cache sh/h/a.txt
    ln /mnt/cache/sh/h/a.txt /mnt/cache/sh/h/b.txt
    { row 'move from primary' f sh/h/a.txt; row 'move from primary' f sh/h/b.txt; } | list
    rm /mnt/cache/sh/h/b.txt
    run_moves
    array_is sh sh/h sh/h/a.txt
    log_lacks "outside this run's plan"

    begin "a file another writer saved over since planning stays for a later run ($tool)" movefilesTool "$tool"
    mk cache sh/r/a.txt
    row 'move from primary' f sh/r/a.txt | list
    printf 'new\n' >/mnt/cache/sh/r/a.new
    mv /mnt/cache/sh/r/a.new /mnt/cache/sh/r/a.txt
    run_moves
    array_is
    cache_is sh sh/r sh/r/a.txt
    content_is /mnt/cache/sh/r/a.txt new
    counter MOVEDFILES 0
    counter NOTMOVEDFILES 0
    counter REPLACEDFILES 1
    log_has "\"/mnt/cache/sh/r/a.txt\" holds another file since this run's plan, left for a later run: \"/mnt/cache/./sh/r/a.txt\""
    log_has "1 files stay on the source until a later run, as one of their names holds another file since this run's plan"

    # a sync keeps its source, so its names are not checked
    begin "a sync row whose name another writer saved over since planning still syncs ($tool)" movefilesTool "$tool" \
        synchronizeCache yes
    mk cache sh/r/a.txt
    row 'sync from primary' f sh/r/a.txt | list
    printf 'new\n' >/mnt/cache/sh/r/a.new
    mv /mnt/cache/sh/r/a.new /mnt/cache/sh/r/a.txt
    run_moves
    content_is /mnt/user0/sh/r/a.txt new
    content_is /mnt/cache/sh/r/a.txt new
    counter REPLACEDFILES 0
    log_lacks 'holds another file since this run'
done

# a group's name linked (an *arr import), renamed or saved over during rsync's copy: every name stays on the cache, and
# the copies go from the array. Unraid's move removes each source itself
for change in linked renamed replaced; do
    begin "a hardlink group whose file was $change during its move stays whole on the cache (rsync)" movefilesTool rsync
    mk cache sh/h/a.txt
    ln /mnt/cache/sh/h/a.txt /mnt/cache/sh/h/b.txt
    { row 'move from primary' f sh/h/a.txt; row 'move from primary' f sh/h/b.txt; } | list
    case $change in
    linked) standin rsync '[ -e /mnt/cache/sh/h/c.txt ] || ln /mnt/cache/sh/h/a.txt /mnt/cache/sh/h/c.txt' ;;
    renamed) after_first_rsync 'mv /mnt/cache/sh/h/b.txt /mnt/cache/sh/h/c.txt' ;;
    *) standin rsync "printf 'new\n' >/mnt/cache/sh/h/b.new && mv /mnt/cache/sh/h/b.new /mnt/cache/sh/h/b.txt" ;;
    esac
    run_moves
    array_is sh sh/h
    counter MOVEDFILES 0
    counter NOTMOVEDFILES 0
    case $change in
    linked)
        cache_is sh sh/h sh/h/a.txt sh/h/b.txt sh/h/c.txt
        check "sh/h/a.txt on the cache has 3 links" 3 "$(stat -c %h /mnt/cache/sh/h/a.txt 2>&1)"
        counter LINKEDFILES 2
        log_has "Gained a name outside this run's plan during its move (3 names, 2 planned), left for a later run: \"/mnt/cache/./sh/h/a.txt\""
        ;;
    renamed)
        cache_is sh sh/h sh/h/a.txt sh/h/c.txt
        check "sh/h/a.txt on the cache has 2 links" 2 "$(stat -c %h /mnt/cache/sh/h/a.txt 2>&1)"
        counter LINKEDFILES 2
        log_has "Gained a name outside this run's plan during its move (2 names, 1 planned), left for a later run: \"/mnt/cache/./sh/h/a.txt\""
        ;;
    *)
        cache_is sh sh/h sh/h/a.txt sh/h/b.txt
        content_is /mnt/cache/sh/h/b.txt new
        counter REPLACEDFILES 2
        log_has '"/mnt/cache/sh/h/b.txt" holds another file since this run'"'"'s plan, left for a later run: "/mnt/cache/./sh/h/a.txt"'
        ;;
    esac
done

# a write once rsync copied the file, of the same size within the same second: the source stays, as rsync's own removal
# kept it
begin "a file rewritten in the second rsync copied it stays on the cache (rsync)" movefilesTool rsync
mk cache sh/h/a.txt
touch -d '@1700000000.100000000' /mnt/cache/sh/h/a.txt
row 'move from primary' f sh/h/a.txt | list
after_first_rsync "printf 'y\n' >/mnt/cache/sh/h/a.txt && touch -d '@1700000000.200000000' /mnt/cache/sh/h/a.txt"
run_moves
content_is /mnt/cache/sh/h/a.txt y
counter MOVEDFILES 0
counter NOTMOVEDFILES 1
log_has 'Still on the source after the move: "/mnt/cache/sh/h/a.txt"'

# a name that left the cache during rsync's copy: its copy goes from the array while the file keeps a name on the cache
# (another of its group's, or a rename found by its inode), else stays, said
for change in group-deleted renamed deleted; do
    begin "a file whose name was $change during its move leaves a copy of that name on the array only if no name is left (rsync)" movefilesTool rsync
    mk cache sh/h/a.txt
    if [ "$change" = group-deleted ]; then
        ln /mnt/cache/sh/h/a.txt /mnt/cache/sh/h/b.txt
        { row 'move from primary' f sh/h/a.txt; row 'move from primary' f sh/h/b.txt; } | list
        after_first_rsync 'rm /mnt/cache/sh/h/b.txt'
    else
        row 'move from primary' f sh/h/a.txt | list
        case $change in
        renamed) after_first_rsync 'mkdir /mnt/cache/sh/k && mv /mnt/cache/sh/h/a.txt /mnt/cache/sh/k/c.txt' ;;
        *) after_first_rsync 'rm /mnt/cache/sh/h/a.txt' ;;
        esac
    fi
    run_moves
    counter NOTMOVEDFILES 0
    case $change in
    group-deleted)
        array_is sh sh/h sh/h/a.txt
        links 1 sh/h/a.txt
        cache_is sh sh/h
        counter MOVEDFILES 1
        counter VANISHEDFILES 1
        log_has 'Gone from the source during its turn: "/mnt/cache/sh/h/b.txt"'
        ;;
    renamed)
        array_is sh sh/h
        cache_is sh sh/h sh/k sh/k/c.txt
        counter MOVEDFILES 0
        counter VANISHEDFILES 1
        log_has 'Gone from the source during its turn: "/mnt/cache/sh/h/a.txt"'
        ;;
    *)
        array_is sh sh/h sh/h/a.txt
        cache_is sh sh/h
        counter MOVEDFILES 1
        log_has 'Gone from the source during its move: its copy "/mnt/user0/sh/h/a.txt" stays, so remove it there if that name was deleted or renamed: "/mnt/cache/sh/h/a.txt"'
        ;;
    esac
done

# a name gone as rsync starts leaves no copy: counted as gone, and an older file at its place on the array is no copy to
# tell of
for there in nothing older; do
    begin "a file gone as rsync starts counts as gone during its turn, with $there on the array (rsync)" movefilesTool rsync
    mk cache sh/h/a.txt
    [ "$there" = nothing ] || { mk user0 sh/h/a.txt && printf 'old file\n' >/mnt/user0/sh/h/a.txt; }
    row 'move from primary' f sh/h/a.txt | list
    # shellcheck disable=SC2016 # the stand-in expands its own $@
    standin rsync 's=${@: -2:1}; [ ! -f "$s" ] || rm -f "$s"'
    run_moves
    if [ "$there" = nothing ]; then
        gone /mnt/user0/sh/h/a.txt
        counter VANISHEDFILES 1
        log_has 'Gone from the source during its turn: "/mnt/cache/sh/h/a.txt"'
    else
        content_is /mnt/user0/sh/h/a.txt 'old file'
    fi
    counter NOTMOVEDFILES 0
    log_lacks 'its copy'
done

# folder rows are never grouped: two with one inode and mtime each move
begin "folder rows sharing inode and mtime across shares"
mkdir -p /mnt/cache/sh1/e /mnt/cache/sh2/e
{ row 'move from primary' d sh1/e 2 1:778 1700000000; row 'move from primary' d sh2/e 2 1:778 1700000000; } | list
run_moves
array_is sh1 sh1/e sh2 sh2/e
cache_is sh1 sh2
counter MOVEDFOLDERS 2
counter VANISHEDFOLDERS 0
counter REMAINING_CACHE_FOLDERS 0
log_has 'Moving "/mnt/cache/./sh1/e"  to  "/mnt/user0/"'
log_has 'Moving "/mnt/cache/./sh2/e"  to  "/mnt/user0/"'
log_lacks 'Gone from the source'

begin "a pass with nothing to move"
mk cache sh/k/k.txt
row 'keep on primary' f sh/k/k.txt | list
run_moves
array_is
cache_is sh sh/k sh/k/k.txt
log_lacks 'Moving'

begin "sync from primary keeps the file and sets the sync date" synchronizeCache yes
mk cache sh/y/f.txt
row 'sync from primary' f sh/y/f.txt | list
run_moves
cache_is sh sh/y sh/y/f.txt
array_is sh sh/y sh/y/f.txt
counter MOVEDFILES 1
counter MOVEDSIZE 2
check "lastCacheSync saved" 'lastCacheSync="1767323045"' "$(grep '^lastCacheSync=' "$T/cfg")"

begin 'sync with a spaced lastCacheSync = "1" replaces it with the new date, on one line' synchronizeCache yes
printf '\n%s\n' 'lastCacheSync = "1"' >>"$T/cfg"
mk cache sh/y/f.txt
row 'sync from primary' f sh/y/f.txt | list
run_moves
check "the lastCacheSync lines" 'lastCacheSync="1767323045"' "$(grep 'lastCacheSync' "$T/cfg")"

O=$MOVERTUNING_OVERRIDE_CFGFOLDER
G="Set last sync date in $T/cfg: 1767323045 = 2026-01-02T030405"
S="Set last sync date in $O/sh.cfg: 1767323045 = 2026-01-02T030405"
# override <cache mode> <line>...: share sh's override with these lines, read as the share loop reads it, then the global
# settings again, as the run restores them
override() {
    local mode=$1
    shift
    mkdir -p "$O"
    printf '%s\n' "$@" >"$O/sh.cfg"
    if ! getMoverSettings "$O/sh.cfg" "$mode" >/dev/null 2>"$T/setting.err" ||
        ! getMoverSettings "$T/cfg" >/dev/null 2>"$T/setting.err"; then
        echo "override: getMoverSettings failed" >&2
        exit 2
    fi
}
# sync_dates <override's lastCacheSync lines> <log lines>: a sync from primary on share sh, then the dates it set
sync_dates() {
    mk cache sh/y/f.txt
    row 'sync from primary' f sh/y/f.txt | list
    run_moves
    check "the override's lastCacheSync" "$1" "$(grep 'lastCacheSync' "$O/sh.cfg" 2>&1)"
    check "the sync date log lines" "$2" "$(log | grep 'last sync date')"
}

begin 'sync on a share whose override sets Synchronize to Yes sets its sync date, the global one once' synchronizeCache yes
override yes 'moverOverride="yes"' 'synchronizeCache="yes"'
sync_dates 'lastCacheSync="1767323045"' "$G"$'\n'"$S"
check "the global lastCacheSync" 'lastCacheSync="1767323045"' "$(grep 'lastCacheSync' "$T/cfg")"

begin 'with Synchronize off globally, only the override that syncs gets the sync date'
override yes 'moverOverride="yes"' 'synchronizeCache="yes"'
sync_dates 'lastCacheSync="1767323045"' "$S"
check "the global lastCacheSync" "" "$(grep 'lastCacheSync' "$T/cfg")"

# an override's date moves only when the run reads its own Synchronize as Yes: on a cache:prefer share it reads none
for c in 'prefer|synchronizeCache="yes"' 'yes|' 'yes|synchronizeCache="no"'; do
    mode=${c%%|*} own=${c#*|}
    begin "an override on a cache:$mode share with ${own:-no Synchronize of its own} keeps its sync date" synchronizeCache yes
    override "$mode" 'moverOverride="yes"' 'lastCacheSync="5"' ${own:+"$own"}
    sync_dates 'lastCacheSync="5"' "$G"
done

begin "the share loop reads each active override with its share's cache mode: only the cache:yes one gets the sync date" \
    synchronizeCache yes
# shares on a pool not here: the loop reads their settings, then skips them. overrideFlag as age_mover starts it
# shellcheck disable=SC2034 # read by createFilteredFilelist
CFGPATH=$T/shares FILTERED_FILELIST=$T/filtered overrideFlag=0
mkdir -p "$CFGPATH" "$O"
printf '%s\n' 'shareUseCache="yes"' 'shareCachePool="nopool"' >"$CFGPATH/sh.cfg"
printf '%s\n' 'shareUseCache="prefer"' 'shareCachePool="nopool"' >"$CFGPATH/sp.cfg"
# gone: an override whose share has no share config, so the loop never reads it
for s in sh sp gone; do printf '%s\n' 'moverOverride="yes"' 'synchronizeCache="yes"' 'lastCacheSync="5"' >"$O/$s.cfg"; done
createFilteredFilelist >/dev/null 2>"$T/loop.err"
rc=$?
check "the share loop returned 0 with nothing on stderr" "0|" "$rc|$(cat "$T/loop.err")"
# no share left out, so no notification of one
notices ''
sync_dates 'lastCacheSync="1767323045"' "$G"$'\n'"$S"
check "the cache:prefer share's override" 'lastCacheSync="5"' "$(grep 'lastCacheSync' "$O/sp.cfg")"
check "the override with no share config" 'lastCacheSync="5"' "$(grep 'lastCacheSync' "$O/gone.cfg")"
rm -rf "$CFGPATH" "$T/filtered" "$T/loop.err" "$O/sp.cfg" "$O/gone.cfg"

begin "a skip list whose Windows line endings cannot be converted: the log says so, and a short line in the notice" \
    movingThreshold 0 filelistf yes filelistv "$T/skip.txt"
# shellcheck disable=SC2034 # read by createFilteredFilelist
CFGPATH=$T/shares FILTERED_FILELIST=$T/filtered overrideFlag=0
mkdir -p "$CFGPATH"
printf '%s\n' 'shareUseCache="yes"' 'shareCachePool="cache"' >"$CFGPATH/sh.cfg"
mk cache sh/a.txt
printf '/mnt/user/sh/b.txt\r\n' >"$T/skip.txt"
# as on a flash drive gone read-only: the list cannot be rewritten in place
# shellcheck disable=SC2016 # the stand-in expands its own $1
standin sed '[ "$1" != -i ] || exit 1'
createFilteredFilelist >/dev/null 2>"$T/loop.err"
rm -f "$T/bin/sed" && hash -r
check "nothing on stderr" "" "$(cat "$T/loop.err")"
log_has "Error: Failed to convert CRLF line endings in $T/skip.txt. Check file permissions."
notices "warning|Ignore list $T/skip.txt: its Windows line endings could not be converted"
rm -rf "$CFGPATH" "$T/filtered" "$T/loop.err" "$T/skip.txt"

begin "a share whose override cannot be read is left out of the share loop, beside one that is listed" movingThreshold 0
# shellcheck disable=SC2034 # read by createFilteredFilelist
CFGPATH=$T/shares FILTERED_FILELIST=$T/filtered overrideFlag=0
mkdir -p "$CFGPATH" "$O"
for s in sh su; do printf '%s\n' 'shareUseCache="yes"' 'shareCachePool="cache"' >"$CFGPATH/$s.cfg"; done
mk cache sh/a.txt su/b.txt
# a failing flash drive: the override opens and its read fails (EIO)
ln -sfn /proc/self/mem "$O/su.cfg"
createFilteredFilelist >/dev/null 2>"$T/loop.err"
check "nothing on stderr" "" "$(cat "$T/loop.err")"
check "the listed files" /mnt/cache/sh/a.txt "$(awk -F'|' 'NR > 1 { print $NF }' "$T/filtered")"
log_has "Error: \"$O/su.cfg\" cannot be read, so the share is not moved."
notices "warning|Shares not moved, their settings unreadable, empty or invalid: su"
log_has "Error: shares not moved, as their settings cannot be read, are empty or are not valid: su"
rm -rf "$CFGPATH" "$T/filtered" "$T/loop.err" "$O"

begin "a share whose override holds no settings is left out of the share loop, as one that cannot be read" movingThreshold 0
# shellcheck disable=SC2034 # read by createFilteredFilelist
CFGPATH=$T/shares FILTERED_FILELIST=$T/filtered overrideFlag=0
mkdir -p "$CFGPATH" "$O"
for s in sh su sv; do printf '%s\n' 'shareUseCache="yes"' 'shareCachePool="cache"' >"$CFGPATH/$s.cfg"; done
mk cache sh/a.txt su/b.txt sv/c.txt
# what a crash during a write can leave: the share would move by the global settings
head -c 4096 /dev/zero >"$O/su.cfg"
ln -sfn /proc/self/mem "$O/sv.cfg"
createFilteredFilelist >/dev/null 2>"$T/loop.err"
check "nothing on stderr" "" "$(cat "$T/loop.err")"
check "the listed files" /mnt/cache/sh/a.txt "$(awk -F'|' 'NR > 1 { print $NF }' "$T/filtered")"
log_has "Error: \"$O/su.cfg\" holds no settings, so the share is not moved."
notices "warning|Shares not moved, their settings unreadable, empty or invalid: su, sv"
rm -rf "$CFGPATH" "$T/filtered" "$T/loop.err" "$O"

begin 'an override removed during the run: the log says its sync date could not be set' synchronizeCache yes
override yes 'moverOverride="yes"' 'synchronizeCache="yes"'
rm "$O/sh.cfg"
sync_dates "grep: $O/sh.cfg: No such file or directory" "$G"$'\n'"Could not set last sync date in $O/sh.cfg (No such file or directory)"
check "nothing is written in the override folder" "" "$(ls -A "$O")"
rm -rf "$O"

begin 'sync with synchronizeCache= "yes" sets the sync date' synchronizeCache yes
sed -i 's/^synchronizeCache=.*/synchronizeCache= "yes"/' "$T/cfg"
mk cache sh/y/f.txt
row 'sync from primary' f sh/y/f.txt | list
run_moves
check "lastCacheSync saved" 'lastCacheSync="1767323045"' "$(grep '^lastCacheSync=' "$T/cfg")"

# the in-use check covers every name of a hardlink group: here only the second name is open. A helper that does not
# compile leaves the check to fuser
shipped=$FILES_IN_USE_HELPER
for helper in shipped 'not compiling'; do
    begin "a hardlink group with one name held open, beside a free file, $helper helper"
    [ "$helper" = shipped ] || FILES_IN_USE_HELPER=$T/no_such_helper
    mk cache sh/u/a.txt sh/u/free.txt
    ln /mnt/cache/sh/u/a.txt /mnt/cache/sh/u/b.txt
    for n in a b free; do row 'move from primary' f "sh/u/$n.txt"; done | list
    sleep 60 9</mnt/cache/sh/u/b.txt &
    holder=$!
    for _ in {1..100}; do [ "$(readlink "/proc/$holder/fd/9" 2>/dev/null)" = /mnt/cache/sh/u/b.txt ] && break; sleep 0.05; done
    check "the holder has b.txt open" /mnt/cache/sh/u/b.txt "$(readlink "/proc/$holder/fd/9" 2>/dev/null)"
    run_moves
    kill "$holder"
    wait "$holder" 2>/dev/null
    FILES_IN_USE_HELPER=$shipped
    cache_is sh sh/u sh/u/a.txt sh/u/b.txt
    array_is sh sh/u sh/u/free.txt
    counter INUSEFILES 2
    counter MOVEDFILES 1
    log_has 'In use, left for a later run: "/mnt/cache/./sh/u/a.txt" "/mnt/cache/./sh/u/b.txt"'
    log_has '2 files were in use and stay on the source until a later run'
    if [ "$helper" = shipped ]; then
        log_lacks 'helper could not start'
    elif command -v perl >/dev/null; then
        log_has 'The file lease helper could not start'
    else
        log_has 'Perl not found'
    fi
    log_lacks 'could not be checked for use'
done

begin "a file whose in-use check gives no answer stays, counted apart from the files in use"
mk cache sh/u/a.txt
row 'move from primary' f sh/u/a.txt | list
for c in perl fuser; do
    printf '#!/bin/bash\ncase " $* " in *" /mnt/cache/"*) exit 2 ;; esac\nexec %q "$@"\n' "$(PATH=${PATH#"$T/bin:"} command -v "$c")" >"$T/bin/$c"
    chmod 755 "$T/bin/$c"
done
hash -r
run_moves
rm -f "$T/bin/perl" "$T/bin/fuser"
hash -r
cache_is sh sh/u sh/u/a.txt
counter UNCHECKEDFILES 1
counter INUSEFILES 0
log_has 'Could not be checked for use, left for a later run: "/mnt/cache/./sh/u/a.txt"'
log_has '1 files could not be checked for use and stay on the source until a later run'
log_lacks 'In use, left for a later run'
log_lacks 'were in use'

# the rows rsync takes onto the array, by tool, storage and action: it would put a folder in the place of a file or link there
for way in 'rsync|cache|move from primary|secondary' 'rsync|other2|move from secondary|primary' \
    {rsync,move}'|other|move unattended to secondary|secondary' {rsync,move}'|other|move unattended to primary|primary'; do
    IFS='|' read -r tool from action storage <<<"$way"
    for there in file link; do for mode in no yes; do
        begin "a $there on the array stays where a folder of its name would go, and what is in that folder stays too ($action, $tool, testmode $mode)" \
            movefilesTool "$tool" testmode "$mode"
        mk disk2 real/in.txt
        mkdir -p /mnt/user0/sh "/mnt/$from/sh/empty"
        for f in d empty; do
            if [ $there = file ]; then printf 'the only copy\n' >"/mnt/user0/sh/$f"; else ln -s /mnt/disk2/real "/mnt/user0/sh/$f"; fi
        done
        mk "$from" sh/d/f.txt sh/moves.txt
        for r in f:sh/d/f.txt d:sh/empty f:sh/moves.txt; do ROW_FROM=/mnt/$from ROW_TO=/mnt/user0 row "$action" "${r%%:*}" "${r#*:}"; done | list
        run_moves
        for f in d empty; do
            if [ $there = file ]; then content_is "/mnt/user0/sh/$f" 'the only copy'; else check "the link $f" /mnt/disk2/real "$(readlink "/mnt/user0/sh/$f")"; fi
        done
        holds disk2 real real/in.txt
        tm=""; [ $mode = no ] || tm='TEST MODE: '
        log_has "${tm}Left where it is, as the $storage holds a file or a link at \"/mnt/user0/sh/d\", where the mover needs a folder: \"/mnt/$from/sh/d/f.txt\""
        log_has "${tm}Left where it is, as the $storage holds a file or a link at \"/mnt/user0/sh/empty\", where the mover needs a folder: \"/mnt/$from/sh/empty\""
        if [ $mode = no ]; then
            holds "$from" sh sh/d sh/d/f.txt sh/empty
            array_is sh sh/d sh/empty sh/moves.txt
        else
            holds "$from" sh sh/d sh/d/f.txt sh/empty sh/moves.txt
            array_is sh sh/d sh/empty
        fi
        counter MOVEDFILES 1
        counter MOVEDFOLDERS 0
        counter NOTMOVEDFILES 1
        counter NOTMOVEDFOLDERS 1
    done; done
done

begin "test mode says of a sync too that a file on the array in its folder's place stays" testmode yes synchronizeCache yes
mk cache sh/d/f.txt
mk user0 sh/d
row 'sync from primary' f sh/d/f.txt | list
run_moves
log_has 'TEST MODE: Left where it is, as the secondary holds a file or a link at "/mnt/user0/sh/d", where the mover needs a folder: "/mnt/cache/sh/d/f.txt"'
counter MOVEDFILES 0
counter NOTMOVEDFILES 1

begin "a file moved to the array is still there after a folder of its name was made on the pool, and a notice counts what stays" \
    movefilesTool rsync movingThreshold 0 freeingThreshold 0 fillupThreshold 100
mk cache sh/notes
printf 'the only copy\n' >/mnt/cache/sh/notes
planned 'shareUseCache="yes"\nshareCachePool="cache"' 'move from primary|/mnt/cache|/mnt/user0|sh/notes'
content_is /mnt/user0/sh/notes 'the only copy'
mk cache sh/notes/today.txt
again
planned 'shareUseCache="yes"\nshareCachePool="cache"' 'move from primary|/mnt/cache|/mnt/user0|sh/notes/today.txt'
content_is /mnt/user0/sh/notes 'the only copy'
content_is /mnt/cache/sh/notes/today.txt x
ELAPSED_TIME=' 1 sec' reportTotals
notices "$(notice_text warning 'No files moved or synchronized in 1 sec. 1 files not moved. 1 problem: 1 files and 0 folders (2B) could not be moved or synchronized.' \
    '• 1 files and 0 folders (2B) could not be moved or synchronized' '' "$DETAILS")"

finish
