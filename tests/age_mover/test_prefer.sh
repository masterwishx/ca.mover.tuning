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

begin "Rebalance moves a cache:prefer share's file on another pool to its pool, the array holding no folder of the share, and copies nothing to the array, with Synchronize on" \
    rebalanceShares yes synchronizeCache yes
mkdir -p /mnt/cache/sh
mk other sh/f.txt
planned "$prefer" "move unattended to primary|/mnt/other|/mnt/cache|sh/f.txt"
content_is /mnt/cache/sh/f.txt x
holds other sh
holds user0
counter MOVEDFILES 1

begin "Rebalance moves a cache:prefer share's file on another pool to its pool, its secondary pool holding no folder of the share" \
    rebalanceShares yes
mkdir -p /mnt/cache/sh
mk other sh/f.txt
planned "$prefer"'\nshareCachePool2="fast"' "move unattended to primary|/mnt/other|/mnt/cache|sh/f.txt"
content_is /mnt/cache/sh/f.txt x
holds other sh
plan_log_lacks 'Created'

for rb in no yes; do
    begin "a cache:prefer share's file on its secondary pool moves to its pool (Rebalance $rb)" rebalanceShares $rb
    mkdir -p /mnt/cache/sh
    mk other sh/f.txt
    planned "$prefer"'\nshareCachePool2="other"' "move from secondary|/mnt/other|/mnt/cache|sh/f.txt"
    plan_log_lacks 'stored outside their primary or secondary storages'
    content_is /mnt/cache/sh/f.txt x
    holds other sh

    begin "a cache:prefer share's file on its secondary pool stays there while its pool is over the fill-up limit (Rebalance $rb)" \
        rebalanceShares $rb fillupThreshold 0
    mkdir -p /mnt/cache/sh
    mk other sh/f.txt
    planned "$prefer"'\nshareCachePool2="other"' "keep on secondary|/mnt/other|none|sh/f.txt"
    plan_log_lacks 'stored outside their primary or secondary storages'
done

# with no folder to walk, find would list the folder it runs in
for second in array pool; do
    begin "a cache:prefer share with no folder on its secondary $second nor on another pool is skipped, with Rebalance on" rebalanceShares yes
    mkdir -p /mnt/cache/sh
    if [ $second = array ]; then
        planned "$prefer" ""
        plan_log_has 'Nothing to bring back: this cache:prefer share has no files on the array (no "sh" folder on any array disk).'
    else
        planned "$prefer"'\nshareCachePool2="fast"' ""
        plan_log_has 'Nothing to bring back: this cache:prefer share has no files on secondary storage ("/mnt/fast/sh" does not exist).'
    fi
    check "the list holds no file" 1 "$(wc -l <"$T/filtered")"
done

# the share's folder, which Clean folders or Clean datasets can take once the share's files leave the pool
for fs in xfs zfs; do
    made='"/mnt/cache/sh" for the files that come to it'
    begin "a cache:prefer share whose pool holds no folder of it gets one there$([ $fs = zfs ] && echo ', a dataset on a ZFS pool,') owned as its array folder, and its file moves in"
    [ $fs = xfs ] || printf '/mnt/cache\n' >"$T/zfs"
    mk disk1 sh/f.txt
    chown 99:100 /mnt/disk1/sh && chmod 777 /mnt/disk1/sh
    planned "$prefer" "move from secondary|/mnt/disk1|/mnt/cache|sh/f.txt"
    content_is /mnt/cache/sh/f.txt x
    holds disk1 sh
    check "the folder's owner and mode" "99:100 777" "$(stat -c '%u:%g %a' /mnt/cache/sh)"
    if [ $fs = zfs ]; then
        plan_log_has "Created ${made/ for/ as ZFS dataset [cache/sh] for}"
        check "zfs create ran once" 1 "$(grep -cx 'zfs create cache/sh' "$T/zfs.calls")"
    else
        plan_log_has "Created $made"
    fi
done

begin "a cache:prefer share's rows for its hidden and skipped files name its pool, where they are" ignoreHidden yes filetypesf yes \
    filetypesv iso
mk cache sh/a.iso sh/.h
mk disk1 sh/f.txt
planned "$prefer" "move from secondary|/mnt/disk1|/mnt/cache|sh/f.txt"$'\n'"keep on primary|/mnt/cache|none|sh/ hidden files"$'\n'"keep on primary|/mnt/cache|none|sh/**/*.iso"
check "the rows' names" "/mnt/cache/sh/ hidden files"$'\n'"/mnt/cache/sh/**/*.iso" "$(awk -F'|' '$4 == "skipped" { print $13 }' "$T/filtered")"

begin "in test mode, a cache:prefer share whose pool holds no folder of it only says it would make one, and counts no hidden or skipped file there" \
    testmode yes ignoreHidden yes filetypesf yes filetypesv iso
mk disk1 sh/f.txt
planned "$prefer" "move from secondary|/mnt/disk1|/mnt/cache|sh/f.txt"$'\n'"keep on primary|/mnt/cache|none|sh/ hidden files"
check "the hidden files' size" 0 "$(awk -F'|' '$15 == "sh/ hidden files" { print $5 }' "$MOVER_ACTIONLIST")"
holds cache
holds disk1 sh sh/f.txt
plan_log_has 'TEST MODE: Would create "/mnt/cache/sh" for the files that come to it'
plan_log_lacks 'Error calculating size'

begin "in test mode, a cache:prefer share whose pool holds its folder says nothing of making one" testmode yes
mk disk1 sh/f.txt
mkdir -p /mnt/cache/sh
planned "$prefer" "move from secondary|/mnt/disk1|/mnt/cache|sh/f.txt"
plan_log_lacks 'Would create'

# chown: the stand-in fails on the new folder
for fail in zfs unmounted unlisted mkdir chown pool-unmounted; do
    begin "a cache:prefer share whose folder cannot be made on its pool ($fail) is skipped with a warning, its file left on the array"
    mk disk1 sh/f.txt
    printf '/mnt/cache\n' >"$T/zfs"
    case $fail in
    zfs)
        echo create >"$T/zfs.fail" && echo 'permission denied' >"$T/zfs.reason"
        why="zfs: permission denied"
        ;;
    unmounted)
        : >"$T/zfs.unmounted"
        why="ZFS dataset [cache/sh] is not mounted there"
        ;;
    # the pool is mounted and read as ZFS, but findmnt finds no dataset mounted at it
    unlisted)
        : >"$T/zfs"
        # shellcheck disable=SC2034 # read by is_zfs_pool
        POOL_FSTYPE_CACHE[cache]=zfs
        why="no ZFS dataset is mounted at /mnt/cache"
        ;;
    mkdir)
        : >"$T/zfs"
        : >/mnt/cache/sh
        why="mkdir: cannot create directory '/mnt/cache/sh': File exists"
        ;;
    chown)
        : >"$T/zfs"
        # shellcheck disable=SC2016 # the stand-in expands its own $* and $@
        printf '#!/bin/bash\ncase "$*" in *" -- /mnt/cache/sh") echo "chown: changing ownership of %s: Operation not permitted" >&2; exit 1 ;; esac\nexec %q "$@"\n' \
            "'/mnt/cache/sh'" "$(PATH=${PATH#"$T/bin:"} command -v chown)" >"$T/bin/chown" && chmod 755 "$T/bin/chown" && hash -r
        why="chown: changing ownership of '/mnt/cache/sh': Operation not permitted"
        ;;
    pool-unmounted)
        : >"$T/mounts"
        why="/mnt/cache is not mounted"
        ;;
    esac
    planned "$prefer" ""
    rm -f "$T/bin/chown" && hash -r
    unset 'POOL_FSTYPE_CACHE[cache]'
    holds disk1 sh sh/f.txt
    notices "warning|Share sh was skipped: its folder /mnt/cache/sh on the primary storage was missing, and creating it failed ($why). Its files stay where they are."
done

for fs in xfs zfs; do
    begin "a cache:prefer share whose folder another process makes on its $fs pool as the mover tries goes on, and its file moves in"
    mk disk1 sh/f.txt
    if [ $fs = zfs ]; then
        printf '/mnt/cache\n' >"$T/zfs"
        printf 'mkdir /mnt/cache/sh && printf "/mnt/cache/sh\\tcache/sh\\n" >>%q\n' "$T/zfs" >"$T/zfs.on_create"
        echo create >"$T/zfs.fail" && echo 'dataset already exists' >"$T/zfs.reason"
    else
        # shellcheck disable=SC2016 # the stand-in expands its own $* and $@
        printf '#!/bin/bash\n[ "$*" != "-- /mnt/cache/sh" ] || { %q "$@"; echo "mkdir: cannot create directory %s: File exists" >&2; exit 1; }\nexec %q "$@"\n' \
            "$(PATH=${PATH#"$T/bin:"} command -v mkdir)" "'/mnt/cache/sh'" "$(PATH=${PATH#"$T/bin:"} command -v mkdir)" >"$T/bin/mkdir"
        chmod 755 "$T/bin/mkdir" && hash -r
    fi
    planned "$prefer" "move from secondary|/mnt/disk1|/mnt/cache|sh/f.txt"
    rm -f "$T/bin/mkdir" && hash -r
    content_is /mnt/cache/sh/f.txt x
    plan_log_lacks 'Created'
    notices ""
done

for name in "Movies 4K" "Movies_4K-x.y"; do
    made="a plain folder"
    [ "$name" = "Movies 4K" ] || made="a dataset"
    begin "a share named \"$name\" gets $made on a ZFS pool, with its array folder's owner and mode"
    printf '/mnt/cache\n' >"$T/zfs"
    mkdir -p "/mnt/disk1/$name" && chown 99:100 "/mnt/disk1/$name" && chmod 777 "/mnt/disk1/$name"
    # first the folder itself, as a cache:only share's call; with no move after, the owner and mode are makeShareFolder's
    PRIMARYSTORAGENAME=cache SHARENAME=$name makeShareFolder "/mnt/cache/$name" "/mnt/cache/$name" "/mnt/disk1/$name" >/dev/null 2>"$T/err"
    check "makeShareFolder wrote nothing on stderr" "" "$(cat "$T/err")"
    check "the folder's owner and mode" "99:100 777" "$(stat -c '%u:%g %a' "/mnt/cache/$name" 2>&1)"
    if [ "$made" = "a dataset" ]; then
        check "zfs create's calls" "zfs create cache/$name" "$(grep '^zfs create' "$T/zfs.calls" 2>&1)"
    else
        check "zfs create's calls" "" "$(grep '^zfs create' "$T/zfs.calls" 2>/dev/null)"
    fi
    log_has "Created \"/mnt/cache/$name\""
    notices ""
done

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
