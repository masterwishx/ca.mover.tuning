#!/bin/bash
# The age filter and Move Size decide moves only, in the planner, for every cache mode: younger and smaller files stay where
# they are, and a cache:yes share syncs them when it synchronizes, through the real share loop, holds, planner and moves; the
# list keeps each file's modification time for the sync, its device:inode, and its header on its first line.
. "$(dirname "$0")/lib.sh"
ident_cfg

yes='shareUseCache="yes"\nshareCachePool="cache"'
prefer='shareUseCache="prefer"\nshareCachePool="cache"'
# every file of the pool is due to move but for the age filter
MOVE=(movingThreshold 0 freeingThreshold 0 age yes daysold 5)
# other_share [key="value"]...: share sh2 on the pool too, with its own settings: these, the global ones otherwise
other_share() {
    mkdir -p "$T/shares" "$T/shareOverrideConfig" /mnt/cache/sh2
    printf 'shareUseCache="yes"\nshareCachePool="cache"\n' >"$T/shares/sh2.cfg"
    printf '%s\n' 'moverOverride="yes"' "$@" >"$T/shareOverrideConfig/sh2.cfg"
}
# synced_whole [first]: a hardlink group of sh and sh2 that stays whole, syncs whole (sh2/b.txt first, else the given
# name), and leaves lastCacheSync free to advance
synced_whole() {
    local first=${1:-sh2/b.txt} second=sh/a.txt
    [ "$first" = sh2/b.txt ] || second=sh2/b.txt
    planned "$yes" "sync from primary|/mnt/cache|/mnt/user0|$first"$'\n'"sync from primary|/mnt/cache|/mnt/user0|$second"
    cache_is sh sh/a.txt sh2 sh2/b.txt
    links 2 sh/a.txt
    check "the run does not mark the sync incomplete" 0 "$(cat "$T/syncfailed")"
    plan_log_lacks 'some of their hardlinks are not in the list'
    rm -rf "$T/shares/sh2.cfg" "$T/shareOverrideConfig"
}
# the line holdPartialHardlinks logs for a group it holds
HELD_LINE='stay where they are: some of their hardlinks are not in the list of files to move (the ignore list, a filter, or a share this run does not list)'
# listed_ids <before>: each file row of the list names the device:inode stat gave for its path before the run
listed_ids() { check "each file row's INODE is its device:inode" "$1" "$(awk -F'|' 'NR > 1 && $12 == "f" { print $11, $13 }' "$T/filtered" | LC_ALL=C sort)"; }

begin "a synchronizing share's file younger than the age filter stays on its pool and is synchronized; an older one moves" \
    synchronizeCache yes "${MOVE[@]}"
mk cache sh/new.txt sh/old.txt
touch -d '10 days ago' /mnt/cache/sh/old.txt
planned "$yes" "move from primary|/mnt/cache|/mnt/user0|sh/old.txt"$'\n'"sync from primary|/mnt/cache|/mnt/user0|sh/new.txt"
cache_is sh sh/new.txt
array_is sh sh/new.txt sh/old.txt
plan_log_has 'Age applied when planning: files younger than 5 days stay where they are'
plan_log_lacks 'Adding Age'

begin "a share that does not synchronize keeps its file younger than the age filter on its pool, unsynced; an older one moves" "${MOVE[@]}"
mk cache sh/new.txt sh/old.txt
touch -d '10 days ago' /mnt/cache/sh/old.txt
planned "$yes" "move from primary|/mnt/cache|/mnt/user0|sh/old.txt"$'\n'"keep on primary|/mnt/cache|none|sh/new.txt"
cache_is sh sh/new.txt
array_is sh sh/old.txt
plan_log_has 'Age applied when planning: files younger than 5 days stay where they are'
plan_log_lacks 'Age (modification time)'

begin "with CTIME, a file of an old modification time but a new change time, as after a rename, stays and is synchronized" \
    synchronizeCache yes ctime yes "${MOVE[@]}"
mk cache sh/renamed.txt
touch -d '10 days ago' /mnt/cache/sh/renamed.txt
planned "$yes" "sync from primary|/mnt/cache|/mnt/user0|sh/renamed.txt"
cache_is sh sh/renamed.txt
array_is sh sh/renamed.txt

begin "with CTIME and ATIME both on, as a hand-edited config can have them, the change time decides the age, as for find" \
    synchronizeCache yes ctime yes atime yes "${MOVE[@]}"
mk cache sh/a.txt
touch -a -d '10 days ago' /mnt/cache/sh/a.txt
planned "$yes" "sync from primary|/mnt/cache|/mnt/user0|sh/a.txt"
cache_is sh sh/a.txt

begin "with ATIME, the file of a new access time stays and is synchronized; the one of an old access time moves" \
    synchronizeCache yes atime yes "${MOVE[@]}"
mk cache sh/read.txt sh/unread.txt
touch -m -d '10 days ago' /mnt/cache/sh/read.txt
touch -a -d '10 days ago' /mnt/cache/sh/unread.txt
planned "$yes" "move from primary|/mnt/cache|/mnt/user0|sh/unread.txt"$'\n'"sync from primary|/mnt/cache|/mnt/user0|sh/read.txt"
cache_is sh sh/read.txt
array_is sh sh/read.txt sh/unread.txt

begin "a hardlink pair younger than the age filter stays whole and is synchronized whole" synchronizeCache yes "${MOVE[@]}"
mk cache sh/a.txt
ln /mnt/cache/sh/a.txt /mnt/cache/sh/b.txt
ids=$(stat -c '%d:%i %n' /mnt/cache/sh/a.txt /mnt/cache/sh/b.txt | LC_ALL=C sort)
planned "$yes" "sync from primary|/mnt/cache|/mnt/user0|sh/a.txt"$'\n'"sync from primary|/mnt/cache|/mnt/user0|sh/b.txt"
cache_is sh sh/a.txt sh/b.txt
links 2 sh/a.txt
listed_ids "$ids"

begin "a hardlink group younger than the age filter, across a synchronizing share and one that does not synchronize, stays whole" \
    synchronizeCache yes "${MOVE[@]}"
other_share 'synchronizeCache="no"'
mk cache sh/a.txt
ln /mnt/cache/sh/a.txt /mnt/cache/sh2/b.txt
synced_whole

begin "a hardlink group of the Move Size or less, across a synchronizing share and one that does not synchronize, stays whole" \
    synchronizeCache yes movingThreshold 0 freeingThreshold 0 sizef yes sizeinM 1
other_share 'synchronizeCache="no"'
mk cache sh/a.txt
ln /mnt/cache/sh/a.txt /mnt/cache/sh2/b.txt
synced_whole

# the list time of one is its change time, which the link made new; of the other its old modification time
begin "a hardlink group across a share that lists change times and one that lists modification times stays whole" \
    synchronizeCache yes "${MOVE[@]}"
other_share 'ctime="yes"'
mk cache sh/a.txt
touch -m -d '10 days ago' /mnt/cache/sh/a.txt
ln /mnt/cache/sh/a.txt /mnt/cache/sh2/b.txt
# a cache:yes share moves oldest first: sh lists the older time
synced_whole sh/a.txt

# the same group with no sync: the change-time share's age rule keeps it, though the other share would move it
begin "a hardlink group across a share that lists change times and one that lists modification times stays, with no sync" \
    "${MOVE[@]}"
other_share 'ctime="yes"'
mk cache sh/a.txt
touch -m -d '10 days ago' /mnt/cache/sh/a.txt
ln /mnt/cache/sh/a.txt /mnt/cache/sh2/b.txt
planned "$yes" "keep on primary|/mnt/cache|none|sh/a.txt"$'\n'"keep on primary|/mnt/cache|none|sh2/b.txt"
cache_is sh sh/a.txt sh2 sh2/b.txt
array_is

# a cache:prefer share's names on its pool are never listed (it walks its secondary); only without a readable record does
# the held group hold lastCacheSync
begin "a hardlink group with a name in a cache:prefer share stays, and lastCacheSync advances unless the record cannot be read" \
    synchronizeCache yes "${MOVE[@]}"
mkdir -p "$T/shares" /mnt/cache/sh2
printf 'shareUseCache="prefer"\nshareCachePool="cache"\n' >"$T/shares/sh2.cfg"
mk cache sh/a.txt sh/c.txt
touch -d '-1 minute' /mnt/cache/sh/c.txt
ln /mnt/cache/sh/a.txt /mnt/cache/sh2/b.txt
planned "$yes" "sync from primary|/mnt/cache|/mnt/user0|sh/c.txt"$'\n'"keep on primary|/mnt/cache|none|sh/a.txt"
plan_log_has "1 files representing 2B $HELD_LINE"
cache_is sh sh/a.txt sh/c.txt sh2 sh2/b.txt
array_is sh sh/c.txt
log_has "Set last sync date in $T/cfg"
# in a later second than a.txt: rows of one second go by inode number
while [ "$EPOCHSECONDS" -le "$(stat -c %Y /mnt/cache/sh/a.txt)" ]; do sleep 0.1; done
printf 'edited\n' >/mnt/cache/sh/c.txt
rm -rf "$T/record" && : >"$T/record"
planned "$yes" "keep on primary|/mnt/cache|none|sh/a.txt"$'\n'"sync from primary|/mnt/cache|/mnt/user0|sh/c.txt"
plan_log_has 'Warning: cannot read or update the sync record'
content_is /mnt/user0/sh/c.txt edited
log_lacks 'Set last sync date'
rm -f "$T/shares/sh2.cfg"

# with the record, the held file is found by its missing record line once the hold lifts, though the mark is past its time
begin "a held hardlink group's file syncs as unrecorded once the hold lifts, with lastCacheSync past its time" \
    synchronizeCache yes "${MOVE[@]}"
# shellcheck disable=SC2034 # read by moverStatusWrite
cfg_set "$T/cfg" lastCacheSync "$EPOCHSECONDS" && getMoverSettings "$T/cfg" >/dev/null 2>&1 && MOVER_PROGRESS=yes
mkdir -p "$T/shares" /mnt/cache/sh2
printf 'shareUseCache="prefer"\nshareCachePool="cache"\n' >"$T/shares/sh2.cfg"
mk cache sh/a.txt
touch -d '-2 hours' /mnt/cache/sh/a.txt
ln /mnt/cache/sh/a.txt /mnt/cache/sh2/b.txt
planned "$yes" "keep on primary|/mnt/cache|none|sh/a.txt"
array_is
rm -f /mnt/cache/sh2/b.txt "$T/shares/sh2.cfg"
planned "$yes" "sync unrecorded from primary|/mnt/cache|/mnt/user0|sh/a.txt"
array_is sh sh/a.txt
cache_is sh sh/a.txt sh2

begin "a hardlink group younger than the age filter, across two shares of which one has no age filter, stays whole on its pool" \
    "${MOVE[@]}"
other_share 'age="no"'
mk cache sh/a.txt
ln /mnt/cache/sh/a.txt /mnt/cache/sh2/b.txt
planned "$yes" "keep on primary|/mnt/cache|none|sh2/b.txt"$'\n'"keep on primary|/mnt/cache|none|sh/a.txt"
cache_is sh sh/a.txt sh2 sh2/b.txt
array_is
rm -rf "$T/shares/sh2.cfg" "$T/shareOverrideConfig"

begin "Rebalance leaves a synchronizing share's younger file on another pool, and moves the older one to the array" \
    rebalanceShares yes synchronizeCache yes "${MOVE[@]}"
mkdir -p /mnt/cache/sh
mk other sh/new.txt sh/old.txt
touch -d '10 days ago' /mnt/other/sh/old.txt
planned "$yes" "move unattended to secondary|/mnt/other|/mnt/user0|sh/old.txt"$'\n'"keep misplaced|/mnt/other|none|sh/new.txt"
holds other sh sh/new.txt
array_is sh sh/old.txt
plan_log_has 'Warning: 1 files are stored outside their primary or secondary storages and this run leaves them there.'

begin "below the moving threshold, a synchronizing share syncs its files younger and older than the age filter" \
    synchronizeCache yes age yes daysold 5 movingThreshold 100
mk cache sh/new.txt sh/old.txt
touch -d '10 days ago' /mnt/cache/sh/old.txt
planned "$yes" "sync from primary|/mnt/cache|/mnt/user0|sh/old.txt"$'\n'"sync from primary|/mnt/cache|/mnt/user0|sh/new.txt"
cache_is sh sh/new.txt sh/old.txt
array_is sh sh/new.txt sh/old.txt

begin "a Move All run moves a synchronizing share's file younger than the age filter" \
    synchronizeCache yes age yes daysold 5 omovercfg yes omoverthresh 0
mk cache sh/new.txt
planned "$yes" "move from primary|/mnt/cache|/mnt/user0|sh/new.txt"
cache_is sh
array_is sh sh/new.txt
plan_log_lacks 'Age applied when planning'

begin "with CTIME, the list holds each file's change time and its modification time, also past the step that drops the array's duplicates" \
    synchronizeCache yes ctime yes
mkdir -p "$T/shares" "$POOLCFG_DIR" /mnt/cache/pr
touch "$POOLCFG_DIR/cache.cfg"
printf 'shareUseCache="yes"\nshareCachePool="cache"\n' >"$T/shares/sh.cfg"
printf 'shareUseCache="prefer"\nshareCachePool="cache"\n' >"$T/shares/pr.cfg"
mk cache sh/k.txt
mk disk1 pr/d.txt
touch -d @1600000000 /mnt/cache/sh/k.txt /mnt/disk1/pr/d.txt
(
    # shellcheck disable=SC2034 # read by createFilteredFilelist
    CFGPATH=$T/shares FILTERED_FILELIST=$T/filtered overrideFlag=0
    createFilteredFilelist
) >/dev/null 2>"$T/plan.err"
check "the share loop wrote nothing on stderr" "" "$(cat "$T/plan.err")"
check "each file's modification time, and whether its listed change time is later" \
    "/mnt/cache/sh/k.txt 1600000000 later"$'\n'"/mnt/disk1/pr/d.txt 1600000000 later" \
    "$(awk -F'|' 'NR > 1 { print $13, $9, ($5 > $9 ? "later" : "not later") }' "$T/filtered" | LC_ALL=C sort)"
rm -rf "$T/shares" "$POOLCFG_DIR"

begin "in a locale that sorts without regard to case, the file list keeps its header on its first line, before the rows of a lowercase pool name"
check "en_US.UTF-8 sorts the pool cache before the header" "cache"$'\n'"PRIMARYSTORAGENAME" \
    "$(printf 'PRIMARYSTORAGENAME\ncache\n' | LC_ALL=en_US.UTF-8 sort 2>&1)"
hdr='PRIMARYSTORAGENAME|SECONDARYSTORAGENAME|SHARENAME|SHAREUSECACHE|MODIFYTIME|PRIMARYSIZETHRESH|POOLUSED|FILESIZE|MTIME|NBLINKS|INODE|FILETYPE|FILEPATH'
ssd='ssd|user0|sh|yes|1|0|0|2|1|1|6|f|/mnt/ssd/sh/b.txt'
cache='cache|user0|sh|yes|1|0|0|2|1|1|5|f|/mnt/cache/sh/a.txt'
unsorted=$hdr$'\n'$ssd$'\n'$cache
echo "$unsorted" >"$T/filtered"
(export LC_ALL=en_US.UTF-8 && FILTERED_FILELIST=$T/filtered sortFilelist) 2>"$T/plan.err"
check "sorting wrote nothing on stderr" "" "$(cat "$T/plan.err")"
check "the header, then the rows by pool" "$hdr"$'\n'"$cache"$'\n'"$ssd" "$(cat "$T/filtered")"
check "no temporary list is left" "" "$(compgen -G "$T/filtered.*")"

begin "a file list whose rows cannot be read is left as it was, and the log says it could not be sorted"
echo "$unsorted" >"$T/filtered"
# shellcheck disable=SC2329 # called by sortFilelist: a tail that fails stands in for a failed read of the list
(tail() { return 1; } && FILTERED_FILELIST=$T/filtered sortFilelist)
check "the list as it was" "$unsorted" "$(cat "$T/filtered")"
log_has "Error sorting the file list $T/filtered"
check "no temporary list is left" "" "$(compgen -G "$T/filtered.*")"

begin "a cache:prefer share's file on the array younger than the age filter stays there; an older one comes to the pool" \
    synchronizeCache yes age yes daysold 5
mkdir -p /mnt/cache/sh
mk disk1 sh/new.txt sh/old.txt
touch -d '10 days ago' /mnt/disk1/sh/old.txt
# both array rows go through the duplicate pass; a cache:prefer share lists its newest first
ids=$(stat -c '%d:%i %n' /mnt/disk1/sh/new.txt /mnt/disk1/sh/old.txt | LC_ALL=C sort)
planned "$prefer" "keep on secondary|/mnt/disk1|none|sh/new.txt"$'\n'"move from secondary|/mnt/disk1|/mnt/cache|sh/old.txt"
listed_ids "$ids"
holds disk1 sh sh/new.txt
cache_is sh sh/old.txt
plan_log_has 'Age applied when planning: files younger than 5 days stay where they are'
plan_log_lacks 'Adding Age'

begin "with CTIME, a cache:prefer share's file on the array of an old modification time but a new change time stays there" \
    ctime yes age yes daysold 5
mkdir -p /mnt/cache/sh
mk disk1 sh/renamed.txt
touch -d '10 days ago' /mnt/disk1/sh/renamed.txt
planned "$prefer" "keep on secondary|/mnt/disk1|none|sh/renamed.txt"
holds disk1 sh sh/renamed.txt
cache_is sh

# big <root> <share/path>: a 2 MiB file, over a Move Size of 1 MiB
big() { mkdir -p "/mnt/$1/${2%/*}" && head -c 2097152 /dev/zero >"/mnt/$1/$2"; }

begin "a cache:prefer share's file on the array of the Move Size or less stays there; a larger one comes to the pool" \
    sizef yes sizeinM 1
mkdir -p /mnt/cache/sh
mk disk1 sh/small.txt
touch -d '-1 minute' /mnt/disk1/sh/small.txt
big disk1 sh/big.bin
planned "$prefer" "move from secondary|/mnt/disk1|/mnt/cache|sh/big.bin"$'\n'"keep on secondary|/mnt/disk1|none|sh/small.txt"
holds disk1 sh sh/small.txt
cache_is sh sh/big.bin
plan_log_has 'Move Size applied when planning: files of 1 MiB or less stay where they are'
plan_log_lacks 'Adding Move Size'

begin "Rebalance leaves a cache:only share's misplaced file younger than the age filter where it is, and moves the older one to the pool" \
    rebalanceShares yes age yes daysold 5
mkdir -p /mnt/cache/sh
mk other sh/new.txt sh/old.txt
touch -d '10 days ago' /mnt/other/sh/old.txt
planned 'shareUseCache="only"\nshareCachePool="cache"' \
    "keep misplaced|/mnt/other|none|sh/new.txt"$'\n'"move unattended to primary|/mnt/other|/mnt/cache|sh/old.txt"
holds other sh sh/new.txt
cache_is sh sh/old.txt
plan_log_has 'Warning: 1 files are stored outside their primary or secondary storages and this run leaves them there.'

begin "Rebalance leaves a cache:prefer share's misplaced file younger than the age filter where it is, and moves the older one to the pool" \
    rebalanceShares yes age yes daysold 5
mkdir -p /mnt/cache/sh
mk other sh/new.txt sh/old.txt
touch -d '10 days ago' /mnt/other/sh/old.txt
planned "$prefer" "keep misplaced|/mnt/other|none|sh/new.txt"$'\n'"move unattended to primary|/mnt/other|/mnt/cache|sh/old.txt"
holds other sh sh/new.txt
cache_is sh sh/old.txt

begin "Rebalance leaves a cache:no share's misplaced file of the Move Size or less where it is, and moves a larger one to the array" \
    rebalanceShares yes sizef yes sizeinM 1
mk other sh/small.txt
touch -d '-1 minute' /mnt/other/sh/small.txt
big other sh/big.bin
planned 'shareUseCache="no"\nshareCachePool=""' \
    "move unattended to primary|/mnt/other|/mnt/user0|sh/big.bin"$'\n'"keep misplaced|/mnt/other|none|sh/small.txt"
holds other sh sh/small.txt
array_is sh sh/big.bin
plan_log_has 'Warning: 1 files are stored outside their primary or secondary storages and this run leaves them there.'

# below its moving threshold the share keeps its pool files; the Move Size still keeps the smaller misplaced one
begin "Rebalance leaves a cache:yes share's misplaced file of the Move Size or less where it is below the moving threshold too" \
    rebalanceShares yes movingThreshold 100 sizef yes sizeinM 1
mkdir -p /mnt/cache/sh
mk other sh/small.txt
touch -d '-1 minute' /mnt/other/sh/small.txt
big other sh/big.bin
planned "$yes" "keep misplaced|/mnt/other|none|sh/small.txt"$'\n'"move unattended to secondary|/mnt/other|/mnt/user0|sh/big.bin"
holds other sh sh/small.txt
array_is sh sh/big.bin
plan_log_has 'Move Size applied when planning: files of 1 MiB or less stay where they are'
plan_log_lacks 'Move Size not applied'

# a folder's own size is that of its entry list, not of its files: Move Size is for files, and a folder goes by its age
begin "with Move Size, a cache:yes share's empty folder moves to the array" movingThreshold 0 freeingThreshold 0 sizef yes sizeinM 1
mk cache sh/small.txt
mkdir /mnt/cache/sh/empty
touch -d '-1 minute' /mnt/cache/sh/empty
planned "$yes" "move from primary|/mnt/cache|/mnt/user0|sh/empty"$'\n'"keep on primary|/mnt/cache|none|sh/small.txt"
cache_is sh sh/small.txt
array_is sh sh/empty
counter MOVEDFOLDERS 1

begin "with Move Size, a cache:prefer share's empty folder on the array comes to the pool, and its smaller file stays" \
    sizef yes sizeinM 1
mkdir -p /mnt/cache/sh
mk disk1 sh/small.txt
touch -d '-1 minute' /mnt/disk1/sh/small.txt
mkdir /mnt/disk1/sh/empty
planned "$prefer" "move from secondary|/mnt/disk1|/mnt/cache|sh/empty"$'\n'"keep on secondary|/mnt/disk1|none|sh/small.txt"
cache_is sh sh/empty
holds disk1 sh sh/small.txt

begin "with Move Size and the age filter, a cache:yes share's empty folder younger than the filter stays on its pool" \
    movingThreshold 0 freeingThreshold 0 sizef yes sizeinM 1 age yes daysold 5
mkdir -p /mnt/cache/sh/empty
planned "$yes" "keep on primary|/mnt/cache|none|sh/empty"
cache_is sh sh/empty
array_is

finish
