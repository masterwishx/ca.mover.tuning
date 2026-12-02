#!/bin/bash
# What processTheMoves does today with the planner's rows: where the names land, the counters and the log lines.
. "$(dirname "$0")/lib.sh"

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
    counter MOVEDFILES 0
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

    begin "unattended file staged to the primary, then synced ($tool)" movefilesTool "$tool" synchronizeCache yes
    mk other sh/x/f.txt
    { row 'move unattended to primary' f sh/x/f.txt; row 'sync unattended to secondary' f sh/x/f.txt; } | list
    run_moves
    cache_is sh sh/x sh/x/f.txt
    array_is sh sh/x sh/x/f.txt
    counter MOVEDFILES 1
    counter REMAINING_UNATTENDED_FILES 0
    counter REMAINING_UNATTENDED_SIZE 0
    log_has 'Synchronizing  "/mnt/cache/./sh/x/f.txt"  to  "/mnt/user0/"'
    log_has 'Set last sync date in config file/s: 1767323045 = 2026-01-02T030405'
done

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

    # the first planned name is no longer there to read: the names still present are counted instead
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
        if [ "$change" = replaced ] || [ "$change" = renamed ]; then
            cache_is sh sh/h sh/h/b.txt sh/h/c.txt
        else
            cache_is sh sh/h sh/h/a.txt sh/h/b.txt sh/h/c.txt
        fi
        check "sh/h/b.txt on the cache has 2 links" 2 "$(stat -c %h /mnt/cache/sh/h/b.txt 2>&1)"
        counter MOVEDFILES 0
        counter LINKEDFILES 2
        log_has "Has names outside this run's plan (2 names, 1 planned), left for a later run:"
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

    begin "a staged file hardlinked after planning holds its whole chain ($tool)" movefilesTool "$tool" synchronizeCache yes
    mk other sh/x/f.txt
    { row 'move unattended to primary' f sh/x/f.txt; row 'sync unattended to secondary' f sh/x/f.txt; } | list
    ln /mnt/other/sh/x/f.txt /mnt/other/sh/x/g.txt
    run_moves
    cache_is
    array_is
    holds other sh sh/x sh/x/f.txt sh/x/g.txt
    counter MOVEDFILES 0
    counter LINKEDFILES 1
    counter INUSEFILES 0
    log_has "Has names outside this run's plan (2 names, 1 planned), left for a later run: \"/mnt/other/./sh/x/f.txt\""
    log_lacks 'files were in use'
    log_lacks 'Set last sync date'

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
done
# each disk numbers its own inodes: the group lookup takes only the names on the row's disk
begin "hardlink groups on two disks sharing inode and mtime"
mk disk1 sh/p/a.txt
mk disk2 sh/p/b.txt
ln /mnt/disk1/sh/p/a.txt /mnt/disk1/sh/p/a2.txt
ln /mnt/disk2/sh/p/b.txt /mnt/disk2/sh/p/b2.txt
for n in a a2 b b2; do row 'move from secondary' f "sh/p/$n.txt" 2 777 1700000000; done | list
run_moves
cache_is sh sh/p sh/p/a.txt sh/p/a2.txt sh/p/b.txt sh/p/b2.txt
holds disk1 sh sh/p
holds disk2 sh sh/p
counter MOVEDFILES 4
counter MOVEDSIZE 4

# two ZFS datasets of one pool can give two single-link files the same inode number and mtime: each row moves its own file
begin "single-link files sharing inode and mtime across shares"
mk cache sh1/d/a.txt sh2/d/b.txt
{ row 'move from primary' f sh1/d/a.txt 1 777 1700000000; row 'move from primary' f sh2/d/b.txt 1 777 1700000000; } | list
run_moves
array_is sh1 sh1/d sh1/d/a.txt sh2 sh2/d sh2/d/b.txt
cache_is sh1 sh1/d sh2 sh2/d
counter MOVEDFILES 2
counter MOVEDSIZE 4
counter NOTMOVEDFILES 0
counter REMAINING_CACHE_FILES 0
counter REMAINING_CACHE_SIZE 0
log_has 'Moving "/mnt/cache/./sh1/d/a.txt"  to  "/mnt/user0/"'
log_has 'Moving "/mnt/cache/./sh2/d/b.txt"  to  "/mnt/user0/"'
log_lacks 'Expected 1 files'

# the same for two empty folders
begin "folder rows sharing inode and mtime across shares"
mkdir -p /mnt/cache/sh1/e /mnt/cache/sh2/e
{ row 'move from primary' d sh1/e 2 778 1700000000; row 'move from primary' d sh2/e 2 778 1700000000; } | list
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

begin 'sync on a share whose override reads moverOverride = "yes" sets its sync date' synchronizeCache yes
mkdir -p "$MOVERTUNING_OVERRIDE_CFGFOLDER"
printf '%s\n' 'moverOverride = "yes"' 'synchronizeCache="yes"' >"$MOVERTUNING_OVERRIDE_CFGFOLDER/sh.cfg"
mk cache sh/y/f.txt
row 'sync from primary' f sh/y/f.txt | list
run_moves
check "the override's lastCacheSync" 'lastCacheSync="1767323045"' "$(grep 'lastCacheSync' "$MOVERTUNING_OVERRIDE_CFGFOLDER/sh.cfg")"
rm -f "$MOVERTUNING_OVERRIDE_CFGFOLDER/sh.cfg"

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

finish
