#!/bin/bash
# A cache:prefer share's files come back to its pool as moves whatever Synchronize says, and what Unraid's move tool does
# with a row onto the pool with a name already there.
. "$(dirname "$0")/lib.sh"

prefer='shareUseCache="prefer"\nshareCachePool="cache"'
for tool in rsync move; do
    begin "a cache:prefer share's file on the array moves to its pool with Synchronize on ($tool)" \
        synchronizeCache yes movefilesTool $tool
    mkdir -p /mnt/cache/sh
    mk disk1 sh/f.txt
    planned "$prefer" "move from secondary|/mnt/disk1|/mnt/cache|sh/f.txt"
    content_is /mnt/cache/sh/f.txt x
    holds disk1 sh
    counter MOVEDFILES 1

    begin "a copy an earlier sync left on the array beside its same file on the pool goes ($tool)" \
        synchronizeCache yes movefilesTool $tool
    mk disk1 sh/f.txt
    mkdir -p /mnt/cache/sh && cp -p /mnt/disk1/sh/f.txt /mnt/cache/sh/f.txt
    planned "$prefer" "move from secondary|/mnt/disk1|/mnt/cache|sh/f.txt"
    content_is /mnt/cache/sh/f.txt x
    holds disk1 sh
    log_lacks 'Still on the source'
    counter MOVEDFILES 1
    counter NOTMOVEDFILES 0
done

begin "Rebalance moves a cache:prefer share's file on another pool to its pool and copies nothing to the array, with Synchronize on" \
    rebalanceShares yes synchronizeCache yes
# a cache:prefer share with no folder on the array is skipped before Rebalance looks further
mkdir -p /mnt/cache/sh /mnt/disk1/sh
mk other sh/f.txt
planned "$prefer" "move unattended to primary|/mnt/other|/mnt/cache|sh/f.txt"
content_is /mnt/cache/sh/f.txt x
holds other sh
holds user0
counter MOVEDFILES 1

for mode in no yes; do
    begin "Unraid's move tool $([ $mode = yes ] && echo 'would remove, in test mode,' || echo removes) the array copy of a file already on the pool" \
        movefilesTool move cleanFolders yes testmode $mode
    mk disk1 sh/p/f.txt
    mkdir -p /mnt/cache/sh/p && cp -a /mnt/disk1/sh/p/f.txt /mnt/cache/sh/p/f.txt
    row 'move from secondary' f sh/p/f.txt | list
    run_moves
    content_is /mnt/cache/sh/p/f.txt x
    if [ $mode = yes ]; then
        holds disk1 sh sh/p sh/p/f.txt
        log_has "TEST MODE: Would move as with the Rsync tool, as Unraid's move skips the same file already on the primary: \"/mnt/disk1/./sh/p/f.txt\""
        log_lacks 'Would stay on the source'
    else
        holds disk1 sh
        log_lacks 'Still on the source'
    fi
    counter MOVEDFILES 1
    counter NOTMOVEDFILES 0
done

begin "Unraid's move tool removes a rebalanced copy on another pool whose same file is already on the pool" movefilesTool move
mk other sh/p/f.txt
mkdir -p /mnt/cache/sh/p && cp -p /mnt/other/sh/p/f.txt /mnt/cache/sh/p/f.txt
row 'move unattended to primary' f sh/p/f.txt | list
run_moves
holds other sh sh/p
content_is /mnt/cache/sh/p/f.txt x
counter MOVEDFILES 1
counter NOTMOVEDFILES 0

begin "Unraid's move tool moves the next file itself after removing an array copy already on the pool" movefilesTool move
mk disk1 sh/p/f.txt sh/p/g.txt
mkdir -p /mnt/cache/sh/p && cp -p /mnt/disk1/sh/p/f.txt /mnt/cache/sh/p/f.txt
{ row 'move from secondary' f sh/p/f.txt; row 'move from secondary' f sh/p/g.txt; } | list
run_moves
holds disk1 sh sh/p
content_is /mnt/cache/sh/p/g.txt x
dlog_lacks 'move: /mnt/disk1/sh/p/f.txt'
dlog_has 'move: /mnt/disk1/sh/p/g.txt Success'
counter MOVEDFILES 2

begin "Unraid's move tool removes a linked pair from the array when the pool holds it as one file" movefilesTool move
mk disk1 sh/p/a.txt && ln /mnt/disk1/sh/p/a.txt /mnt/disk1/sh/p/b.txt
mkdir -p /mnt/cache/sh/p && cp -p /mnt/disk1/sh/p/a.txt /mnt/cache/sh/p/a.txt && ln /mnt/cache/sh/p/a.txt /mnt/cache/sh/p/b.txt
{ row 'move from secondary' f sh/p/a.txt; row 'move from secondary' f sh/p/b.txt; } | list
run_moves
holds disk1 sh sh/p
one_file /mnt/cache/sh/p/a.txt /mnt/cache/sh/p/b.txt
counter MOVEDFILES 2
counter NOTMOVEDFILES 0

begin "Unraid's move tool leaves a linked pair on the array when the pool holds its names as separate files" movefilesTool move
mk disk1 sh/p/a.txt && ln /mnt/disk1/sh/p/a.txt /mnt/disk1/sh/p/b.txt
mkdir -p /mnt/cache/sh/p && cp -p /mnt/disk1/sh/p/a.txt /mnt/cache/sh/p/a.txt && cp -p /mnt/disk1/sh/p/a.txt /mnt/cache/sh/p/b.txt
{ row 'move from secondary' f sh/p/a.txt; row 'move from secondary' f sh/p/b.txt; } | list
run_moves
holds disk1 sh sh/p sh/p/a.txt sh/p/b.txt
log_has 'Left where they are, as their copies on the primary are separate files, not hardlinks of one: "/mnt/disk1/./sh/p/a.txt" "/mnt/disk1/./sh/p/b.txt"'
counter MOVEDFILES 0
counter NOTMOVEDFILES 2

for mode in no yes; do
    begin "Unraid's move tool links a linked pair's name not yet on the pool to its copy there, and removes the pair from the array (testmode $mode)" \
        movefilesTool move testmode $mode
    mk disk1 sh/p/a.txt && ln /mnt/disk1/sh/p/a.txt /mnt/disk1/sh/p/b.txt
    mkdir -p /mnt/cache/sh/p && cp -p /mnt/disk1/sh/p/a.txt /mnt/cache/sh/p/a.txt
    { row 'move from secondary' f sh/p/a.txt; row 'move from secondary' f sh/p/b.txt; } | list
    run_moves
    if [ $mode = yes ]; then
        holds disk1 sh sh/p sh/p/a.txt sh/p/b.txt
        cache_is sh sh/p sh/p/a.txt
        log_has "TEST MODE: Would move as with the Rsync tool, as Unraid's move skips the same file already on the primary: \"/mnt/disk1/./sh/p/a.txt\" \"/mnt/disk1/./sh/p/b.txt\""
        log_lacks 'Would stay on the source'
    else
        holds disk1 sh sh/p
        one_file /mnt/cache/sh/p/a.txt /mnt/cache/sh/p/b.txt
        log_lacks 'Still on the source'
    fi
    counter MOVEDFILES 2
    counter NOTMOVEDFILES 0
done

begin "Unraid's move tool removes the name left of a linked pair already on the pool, the other gone before its turn" movefilesTool move
mk disk1 sh/p/a.txt && ln /mnt/disk1/sh/p/a.txt /mnt/disk1/sh/p/b.txt
mkdir -p /mnt/cache/sh/p && cp -p /mnt/disk1/sh/p/a.txt /mnt/cache/sh/p/a.txt && ln /mnt/cache/sh/p/a.txt /mnt/cache/sh/p/b.txt
{ row 'move from secondary' f sh/p/a.txt; row 'move from secondary' f sh/p/b.txt; } | list
rm /mnt/disk1/sh/p/b.txt
run_moves
holds disk1 sh sh/p
log_lacks 'Still on the source'
counter MOVEDFILES 1
counter VANISHEDFILES 1
counter NOTMOVEDFILES 0

begin "Unraid's move tool, in test mode, takes a row whose name is gone before its turn" movefilesTool move testmode yes
mk disk1 sh/p/f.txt
row 'move from secondary' f sh/p/f.txt | list
rm /mnt/disk1/sh/p/f.txt
run_moves
log_has 'TEST MODE: Would move using Unraid move utility'
log_lacks 'as with the Rsync tool'

finish
