#!/bin/bash
# shellcheck disable=SC1091,SC2034 # lib.sh is sourced from this folder and reads CASE
# A ZFS dataset's .zfs, which snapdir=visible shows: the share loop's walks, the sizes and counts below, and Empty Disks
# leave its snapshots out, through the real share loop, planner, moves and unraid_empty_disks; a plain folder's .zfs is walked.
. "$(dirname "$0")/lib.sh"
unraid_paths

yes='shareUseCache="yes"\nshareCachePool="cache"'
prefer='shareUseCache="prefer"\nshareCachePool="cache"'
# every file of the pool is due to move
MOVE=(movingThreshold 0 freeingThreshold 0)
debug2() { [ "${AGE_MOVER_DEBUG:-0}" = 2 ]; }

# a snapshot the walk once mounted is in the mount table too: its own .zfs is inside the pruned one
begin "a share on a ZFS dataset, with a child dataset: neither's snapshots are planned or moved" "${MOVE[@]}"
mk cache sh/a.txt sh/.zfs/snapshot/s1/a.txt sh/c/.zfs/snapshot/s1/b.txt
printf '%s\n' /mnt/cache/sh /mnt/cache/sh/c /mnt/cache/sh/.zfs/snapshot/s1 >"$T/zfs"
planned "$yes" "move from primary|/mnt/cache|/mnt/user0|sh/a.txt"
cache_is sh sh/.zfs sh/.zfs/snapshot sh/.zfs/snapshot/s1 sh/.zfs/snapshot/s1/a.txt sh/c sh/c/.zfs sh/c/.zfs/snapshot \
    sh/c/.zfs/snapshot/s1 sh/c/.zfs/snapshot/s1/b.txt
array_is sh sh/a.txt
if debug2; then
    plan_dlog_has '-path /mnt/cache/sh/.zfs -prune -o'
    plan_dlog_has '-path /mnt/cache/sh/c/.zfs -prune -o'
    plan_dlog_lacks 's1/.zfs'
fi

begin "a folder named .zfs in a share's plain folder on a ZFS pool is a folder like any other: its file moves" "${MOVE[@]}"
mk cache sh/.zfs/k.txt
printf '%s\n' /mnt/cache >"$T/zfs"
planned "$yes" "move from primary|/mnt/cache|/mnt/user0|sh/.zfs/k.txt"
array_is sh sh/.zfs sh/.zfs/k.txt

# find -path takes a glob, and the share loop's walk is eval'd
c='c d[1]\x'
begin "a child dataset whose mountpoint holds a space, a [ and a \\: its snapshots are left out too" "${MOVE[@]}"
mk cache "sh/$c/b.txt" "sh/$c/.zfs/snapshot/s1/b.txt"
printf '%s\n' "/mnt/cache/sh/$c" >"$T/zfs"
planned "$yes" "move from primary|/mnt/cache|/mnt/user0|sh/$c/b.txt"
array_is sh "sh/$c" "sh/$c/b.txt"

begin "with Ignore Hidden Files and a skipped file type, the sizes a share keeps on its pool leave its snapshots out" \
    ignoreHidden yes filetypesf yes filetypesv iso "${MOVE[@]}"
mk cache sh/.h sh/a.iso sh/.zfs/snapshot/s1/.h sh/.zfs/snapshot/s1/a.iso sh/.zfs/snapshot/s1/b.iso
printf '%s\n' /mnt/cache/sh >"$T/zfs"
one=$(du --block-size=1 /mnt/cache/sh/.h | cut -f1)
planned "$yes" "keep on primary|/mnt/cache|none|sh/ hidden files"$'\n'"keep on primary|/mnt/cache|none|sh/**/*.iso"
check "the hidden files' size is sh/.h's alone" "$one" "$(awk -F'|' '$15 == "sh/ hidden files" { print $5 }' "$MOVER_ACTIONLIST")"
check "the skipped type's size is sh/a.iso's alone" "$one" "$(awk -F'|' '$15 == "sh/**/*.iso" { print $5 }' "$MOVER_ACTIONLIST")"

begin "a skip-listed child dataset's size leaves its snapshots out" filelistf yes filelistv "$T/skip.txt" "${MOVE[@]}"
mk cache sh/c/b.txt
one=$(du -s --block-size=1 /mnt/cache/sh/c | cut -f1)
mk cache sh/c/.zfs/snapshot/s1/b.txt
printf '%s\n' /mnt/cache/sh/c >"$T/zfs"
echo /mnt/user/sh/c >"$T/skip.txt"
planned "$yes" "keep on primary|/mnt/cache|none|sh/c/*"$'\n'"keep on primary|/mnt/cache|none|sh/ ignored files"
check "the ignored files' size is sh/c's without its .zfs" "$one" "$(awk -F'|' '$15 == "sh/ ignored files" { print $5 }' "$MOVER_ACTIONLIST")"
rm -f "$T/skip.txt"

begin "a skip-list line inside a dataset's .zfs adds none of its snapshots to the ignored files' size" \
    filelistf yes filelistv "$T/skip.txt" "${MOVE[@]}"
mk cache sh/.zfs/snapshot/s1/b.txt
printf '%s\n' /mnt/cache/sh >"$T/zfs"
echo /mnt/user/sh/.zfs/snapshot >"$T/skip.txt"
planned "$yes" "keep on primary|/mnt/cache|none|sh/.zfs/snapshot/*"$'\n'"keep on primary|/mnt/cache|none|sh/ ignored files"
check "the ignored files' size" 0 "$(awk -F'|' '$15 == "sh/ ignored files" { print $5 }' "$MOVER_ACTIONLIST")"
rm -f "$T/skip.txt"

# the count shows only in the debug log
for second in array pool; do
    begin "a cache:prefer share's count of files to bring back from its dataset on the $second leaves the snapshots out"
    mkdir -p /mnt/cache/sh
    if [ $second = array ]; then
        from=disk1 cfg=$prefer
    else
        from=other cfg=$prefer'\nshareCachePool2="other"'
    fi
    mk "$from" sh/f.txt sh/.zfs/snapshot/s1/f.txt sh/.zfs/snapshot/s1/g.txt
    printf '%s\n' "/mnt/$from/sh" >"$T/zfs"
    planned "$cfg" "move from secondary|/mnt/$from|/mnt/cache|sh/f.txt"
    ! debug2 || plan_dlog_has 'Amount of files on secondary storage: 1'
done

begin "a cache:only share alone on its ZFS pool is the pool's one share: the pool's .zfs is no share"
mkdir -p /mnt/cache/sh /mnt/cache/.zfs/snapshot/s1/sh
printf '%s\n' /mnt/cache /mnt/cache/sh >"$T/zfs"
planned 'shareUseCache="only"\nshareCachePool="cache"' "keep on primary|/mnt/cache|none|sh"
plan_log_has 'Only one share found in cache pool. Skipping cache pool size calculation.'

# a second share makes a second look at the mounts
begin "findmnt failing: one warning, and the walks go on as before, into the snapshots" "${MOVE[@]}"
mk cache sh/.zfs/snapshot/s1/a.txt
mkdir -p /mnt/cache/sh2 "$T/shares"
printf '%b\n' "$yes" >"$T/shares/sh2.cfg"
printf '%s\n' /mnt/cache/sh >"$T/zfs"
touch "$T/zfs.findmnt.fail"
planned "$yes" "move from primary|/mnt/cache|/mnt/user0|sh/.zfs/snapshot/s1/a.txt"
check "the planning log has the warning once" 1 \
    "$(grep -cF "Warning: findmnt cannot list the mounts, so a walk may go into a ZFS dataset's .zfs and mount each snapshot snapdir=visible shows there" "$T/plan.log")"
rm -f "$T/shares/sh2.cfg"

# emptied <stdout lines>: unraid_empty_disks on disk1, as shareUserEmptying names it, for share sh; its output, sorted, as
# the stand-in move and the list of what stayed write it
emptied() {
    mkdir -p /boot/config && printf '%s\n' 'shareUserEmptying="disk1"' >/boot/config/share.cfg
    mkdir -p "$T/shares" && printf '%b\n' "$yes" >"$T/shares/sh.cfg"
    (CFGPATH=$T/shares unraid_empty_disks) >"$T/out" 2>"$T/err"
    check "unraid_empty_disks wrote nothing on stderr" "" "$(cat "$T/err")"
    check "its output" "$1" "$(LC_ALL=C sort "$T/out")"
    rm -f /boot/config/share.cfg
}

# a ZFS array disk whose share folder is a dataset of its own
begin "Empty Disks hands move none of a ZFS disk's snapshots, nor its share dataset's, and lists none as not moved"
mk disk1 sh/a.txt sh/d/b.txt sh/.zfs/snapshot/s1/a.txt .zfs/snapshot/s1/x.txt
printf '%s\n' /mnt/disk1 /mnt/disk1/sh >"$T/zfs"
emptied "$(printf '%s\n' 'move: /mnt/disk1/sh Not moved' 'move: /mnt/disk1/sh/a.txt Success' 'move: /mnt/disk1/sh/d Success' \
    'move: /mnt/disk1/sh/d/b.txt Success')"
cache_is sh sh/a.txt sh/d sh/d/b.txt
holds disk1 .zfs .zfs/snapshot .zfs/snapshot/s1 .zfs/snapshot/s1/x.txt sh sh/.zfs sh/.zfs/snapshot sh/.zfs/snapshot/s1 \
    sh/.zfs/snapshot/s1/a.txt

begin "Empty Disks moves a plain .zfs folder of an XFS disk's share, and lists one outside the shares as not moved"
mk disk1 sh/.zfs/k.txt .zfs/x.txt
echo /mnt/disk1 >>"$T/mounts"
emptied "$(printf '%s\n' 'move: /mnt/disk1/.zfs Not moved' 'move: /mnt/disk1/.zfs/x.txt Not moved' 'move: /mnt/disk1/sh Success' \
    'move: /mnt/disk1/sh/.zfs Success' 'move: /mnt/disk1/sh/.zfs/k.txt Success')"
cache_is sh sh/.zfs sh/.zfs/k.txt
holds disk1 .zfs .zfs/x.txt

finish
