#!/bin/bash
# A hardlink group whose names are in shares with other settings, through the real share loop, holds, planner and moves:
# it moves whole on its first name's decision, stays whole when the age filter or Move Size of any of its shares keeps it,
# or stays whole, and logged, when its shares would move or sync its names in different ways (processTheMoves moves a group
# only as one row).
. "$(dirname "$0")/lib.sh"
ident_cfg

yes='shareUseCache="yes"\nshareCachePool="cache"'
prefer='shareUseCache="prefer"\nshareCachePool="cache"'
SPLIT_LINE='stay where they are: their hardlinks are in shares that would move or sync them in different ways'
# second_share <cfg lines> [key="value"]...: share t beside sh, with these override settings, if any
second_share() {
    mkdir -p "$T/shares"
    printf '%b\n' "$1" >"$T/shares/t.cfg"
    shift
    (($#)) || return 0
    mkdir -p "$T/shareOverrideConfig"
    printf '%s\n' 'moverOverride="yes"' "$@" >"$T/shareOverrideConfig/t.cfg"
}
# run.sh keeps $T for the next test file: no share of this one may reach it
drop_second() { rm -rf "$T/shares/t.cfg" "$T/shares/u.cfg" "$T/shareOverrideConfig"; }
# held_whole <count>: the group stayed, with its log line, and no row of it was refused
held_whole() {
    plan_log_has "$1 files representing 2B $SPLIT_LINE"
    log_lacks 'Expected 2 files'
}

# sh moves (fill-up limit 100%), t keeps (0%): the first name, sh's, decides
begin "an array hardlink group of two cache:prefer shares with different fill-up limits moves whole to the pool, as its first share decides" \
    fillupThreshold 100
second_share "$prefer" 'fillupThreshold="0"'
mkdir -p /mnt/cache/sh /mnt/cache/t
mk disk1 sh/a.txt
mkdir -p /mnt/disk1/t && ln /mnt/disk1/sh/a.txt /mnt/disk1/t/b.txt
planned "$prefer" "move from secondary|/mnt/disk1|/mnt/cache|sh/a.txt"$'\n'"move from secondary|/mnt/disk1|/mnt/cache|t/b.txt"
cache_is sh sh/a.txt t t/b.txt
one_file /mnt/cache/sh/a.txt /mnt/cache/t/b.txt
holds disk1 sh t
log_lacks 'Expected 2 files'
counter MOVEDFILES 2
drop_second

begin "an array hardlink group of two cache:prefer shares with different fill-up limits stays whole on the array, as its first share decides" \
    fillupThreshold 0
second_share "$prefer" 'fillupThreshold="100"'
mkdir -p /mnt/cache/sh /mnt/cache/t
mk disk1 sh/a.txt
mkdir -p /mnt/disk1/t && ln /mnt/disk1/sh/a.txt /mnt/disk1/t/b.txt
planned "$prefer" "keep on secondary|/mnt/disk1|none|sh/a.txt"$'\n'"keep on secondary|/mnt/disk1|none|t/b.txt"
holds disk1 sh sh/a.txt t t/b.txt
cache_is sh t
log_lacks 'Expected 2 files'
drop_second

# t's age filter keeps its name, sh's has none: the first name, sh's, would move it
begin "an array hardlink group of two cache:prefer shares of which one keeps it by its age filter stays whole on the array"
second_share "$prefer" 'age="yes"' 'daysold="5"'
mkdir -p /mnt/cache/sh /mnt/cache/t
mk disk1 sh/a.txt
mkdir -p /mnt/disk1/t && ln /mnt/disk1/sh/a.txt /mnt/disk1/t/b.txt
planned "$prefer" "keep on secondary|/mnt/disk1|none|sh/a.txt"$'\n'"keep on secondary|/mnt/disk1|none|t/b.txt"
holds disk1 sh sh/a.txt t t/b.txt
cache_is sh t
plan_log_lacks 'some of their hardlinks are not in the list'
drop_second

# both names are misplaced on pool other: sh's goes to its array, t's to its pool cache
begin "a hardlink group on another pool, of a cache:yes share and a cache:only share, stays whole there with Rebalance on" \
    rebalanceShares yes movingThreshold 0 freeingThreshold 0
second_share 'shareUseCache="only"\nshareCachePool="cache"'
mkdir -p /mnt/cache/sh /mnt/cache/t
mk other sh/a.txt
mkdir -p /mnt/other/t && ln /mnt/other/sh/a.txt /mnt/other/t/b.txt
planned "$yes" "keep misplaced|/mnt/other|none|t/b.txt"$'\n'"keep misplaced|/mnt/other|none|sh/a.txt"
holds other sh sh/a.txt t t/b.txt
array_is
held_whole 2
drop_second

# both go to the array, but by a cache:yes rebalance and a cache:no one: two rows
begin "a hardlink group on another pool, of a cache:yes share and a cache:no share, stays whole there with Rebalance on" \
    rebalanceShares yes movingThreshold 0 freeingThreshold 0
second_share 'shareUseCache="no"'
mkdir -p /mnt/cache/sh
mk other sh/a.txt
mkdir -p /mnt/other/t && ln /mnt/other/sh/a.txt /mnt/other/t/b.txt
planned "$yes" "keep misplaced|/mnt/other|none|t/b.txt"$'\n'"keep misplaced|/mnt/other|none|sh/a.txt"
holds other sh sh/a.txt t t/b.txt
array_is
held_whole 2
drop_second

# pool cache is sh's primary and, with Rebalance, another pool of t's (primary other2): both go to the array, in two rows
begin "a hardlink group on the primary of one cache:yes share and misplaced for another stays whole there with Rebalance on" \
    rebalanceShares yes movingThreshold 0 freeingThreshold 0
second_share 'shareUseCache="yes"\nshareCachePool="other2"'
mkdir -p /mnt/other2/t
mk cache sh/a.txt
mkdir -p /mnt/cache/t && ln /mnt/cache/sh/a.txt /mnt/cache/t/b.txt
planned "$yes" "keep on primary|/mnt/cache|none|sh/a.txt"$'\n'"keep misplaced|/mnt/cache|none|t/b.txt"
cache_is sh sh/a.txt t t/b.txt
array_is
held_whole 2
drop_second

# a third name, in cache:prefer share u, is never listed on its pool: the group is held as partly listed, and each listed name
# keeps as where it is
begin "a hardlink group partly listed stays whole, its name on its share's primary kept there and its misplaced one kept misplaced" \
    rebalanceShares yes movingThreshold 0 freeingThreshold 0
second_share 'shareUseCache="yes"\nshareCachePool="other2"'
printf '%b\n' "$prefer" >"$T/shares/u.cfg"
mkdir -p /mnt/other2/t /mnt/cache/t /mnt/cache/u
mk cache sh/a.txt
ln /mnt/cache/sh/a.txt /mnt/cache/t/b.txt && ln /mnt/cache/sh/a.txt /mnt/cache/u/c.txt
planned "$yes" "keep on primary|/mnt/cache|none|sh/a.txt"$'\n'"keep misplaced|/mnt/cache|none|t/b.txt"
plan_log_has '2 files representing 2B stay where they are: some of their hardlinks are not in the list of files to move'
plan_log_has 'Warning: 1 files are stored outside their primary or secondary storages and this run leaves them there.'
plan_log_lacks "$SPLIT_LINE"
cache_is sh sh/a.txt t t/b.txt u u/c.txt
array_is
drop_second

# sh frees the pool down to 0%, t down to 100%: the first name, sh's, decides
begin "a hardlink group on the pool of two cache:yes shares with different freeing thresholds moves whole, as its first share decides" \
    movingThreshold 0 freeingThreshold 0
second_share "$yes" 'freeingThreshold="100"'
mk cache sh/a.txt
mkdir -p /mnt/cache/t && ln /mnt/cache/sh/a.txt /mnt/cache/t/b.txt
planned "$yes" "move from primary|/mnt/cache|/mnt/user0|sh/a.txt"$'\n'"move from primary|/mnt/cache|/mnt/user0|t/b.txt"
array_is sh sh/a.txt t t/b.txt
links 2 sh/a.txt
cache_is sh t
log_lacks 'Expected 2 files'
drop_second

# t's secondary is pool other: the group's moves would go to two places
begin "a hardlink group on the pool of two cache:yes shares with different secondaries stays whole there" \
    movingThreshold 0 freeingThreshold 0
second_share "$yes"'\nshareCachePool2="other"'
mk cache sh/a.txt
mkdir -p /mnt/cache/t && ln /mnt/cache/sh/a.txt /mnt/cache/t/b.txt
planned "$yes" "keep on primary|/mnt/cache|none|t/b.txt"$'\n'"keep on primary|/mnt/cache|none|sh/a.txt"
cache_is sh sh/a.txt t t/b.txt
array_is
holds other
held_whole 2
drop_second

# as would its syncs; with the record the held file syncs as unrecorded later, so only without it does lastCacheSync wait
begin "a synchronizing hardlink group on the pool of two cache:yes shares with different secondaries is not synced, and lastCacheSync advances unless the record cannot be read" \
    synchronizeCache yes
second_share "$yes"'\nshareCachePool2="other"'
mk cache sh/a.txt sh/c.txt
# oldest first: the group's rows, before c.txt and after its edit too
touch -d '-2 minutes' /mnt/cache/sh/a.txt
mkdir -p /mnt/cache/t && ln /mnt/cache/sh/a.txt /mnt/cache/t/b.txt
rows="keep on primary|/mnt/cache|none|t/b.txt"$'\n'"keep on primary|/mnt/cache|none|sh/a.txt"$'\n'"sync from primary|/mnt/cache|/mnt/user0|sh/c.txt"
planned "$yes" "$rows"
cache_is sh sh/a.txt sh/c.txt t t/b.txt
array_is sh sh/c.txt
holds other
held_whole 2
log_has "Set last sync date in $T/cfg"
printf 'edited\n' >/mnt/cache/sh/c.txt
rm -rf "$T/record" && : >"$T/record"
planned "$yes" "$rows"
plan_log_has 'Warning: cannot read or update the sync record'
content_is /mnt/user0/sh/c.txt edited
held_whole 2
log_lacks 'Set last sync date'
drop_second

# both are misplaced on pool other and both go to the array as cache:yes rebalances: one row, its size counted once
begin "a hardlink group on another pool, of two cache:yes shares with different primaries and one secondary, moves whole to the array" \
    rebalanceShares yes movingThreshold 0 freeingThreshold 0
second_share 'shareUseCache="yes"\nshareCachePool="other2"'
mkdir -p /mnt/cache/sh /mnt/other2/t
mk other sh/a.txt
mkdir -p /mnt/other/t && ln /mnt/other/sh/a.txt /mnt/other/t/b.txt
planned "$yes" "move unattended to secondary|/mnt/other|/mnt/user0|sh/a.txt"$'\n'"move unattended to secondary|/mnt/other|/mnt/user0|t/b.txt"
array_is sh sh/a.txt t t/b.txt
links 2 sh/a.txt
holds other sh t
plan_log_has 'A total of 2 files and 0 folders representing 2B will be moved/synced:'
plan_log_lacks "$SPLIT_LINE"
drop_second

# t's age filter keeps its name, sh's has none: the first name, sh's, would move it
begin "a hardlink group on another pool, of two cache:yes shares of which one keeps it by its age filter, stays whole there" \
    rebalanceShares yes movingThreshold 0 freeingThreshold 0
second_share 'shareUseCache="yes"\nshareCachePool="other2"' 'age="yes"' 'daysold="5"'
mkdir -p /mnt/cache/sh /mnt/other2/t
mk other sh/a.txt
mkdir -p /mnt/other/t && ln /mnt/other/sh/a.txt /mnt/other/t/b.txt
planned "$yes" "keep misplaced|/mnt/other|none|sh/a.txt"$'\n'"keep misplaced|/mnt/other|none|t/b.txt"
holds other sh sh/a.txt t t/b.txt
array_is
plan_log_lacks "$SPLIT_LINE"
drop_second

finish
