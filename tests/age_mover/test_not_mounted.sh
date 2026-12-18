#!/bin/bash
# A share whose pool or array is not mounted, as Unraid leaves it: no folder under /mnt, or one in RAM. The share loop skips
# the share, with one notice a run for each, and moves nothing to or from it; a primary pool removed from the server keeps its
# advice.
. "$(dirname "$0")/lib.sh"

yes1='shareUseCache="yes"\nshareCachePool="cache"'
line_of() { echo "$1 is not mounted: its shares were skipped"; }
notice_of() { echo "warning|$(line_of "$1")"; }
skipped() {
    plan_log_has "$1 is not mounted: Mover Tuning skips the shares that use it and moves none of their files."
    plan_log_lacks 'Consider removing'
}

for folder in empty gone; do
    begin "a cache:yes share whose pool is set up but not mounted, its folder under /mnt $folder: skipped, with no advice to remove its settings"
    unmounted /mnt/cache
    [ $folder = gone ] && rm -rf /mnt/cache
    planned "$yes1" ""
    skipped /mnt/cache
    notices "$(notice_of /mnt/cache)"
done

begin "a share on a pool removed from the server, no folder and no settings left: skipped, with the advice to remove its settings"
planned 'shareUseCache="yes"\nshareCachePool="gone"' ""
plan_log_has '"/mnt/gone" does not exist. Is the pool still used? Consider removing'
plan_log_lacks 'is not mounted'
notices ""

for folder in there missing; do
    begin "a cache:prefer share whose pool is not mounted, its share folder in RAM $folder: its file stays on the array"
    unmounted /mnt/cache
    [ $folder = there ] && mkdir /mnt/cache/sh
    mk disk1 sh/f.txt
    planned 'shareUseCache="prefer"\nshareCachePool="cache"' ""
    skipped /mnt/cache
    holds disk1 sh sh/f.txt
    if [ $folder = there ]; then holds cache sh; else holds cache; fi
    notices "$(notice_of /mnt/cache)"
done

for second in other user0; do
    for folder in there gone; do
        begin "a cache:yes share over its moving threshold, its secondary $second not mounted, its folder $folder: its file stays on the pool" \
            movingThreshold 0 freeingThreshold 0
        unmounted "/mnt/$second"
        rm -rf "/mnt/${second:?}"
        [ $folder = there ] && mkdir "/mnt/$second"
        mk cache sh/f.txt
        cfg=$yes1
        [ $second = other ] && cfg+='\nshareCachePool2="other"'
        planned "$cfg" ""
        skipped "/mnt/$second"
        holds cache sh sh/f.txt
        holds "$second"
        notices "$(notice_of "/mnt/$second")"
    done
done

begin "Rebalance leaves a cache:no share's file on its pool while the array is not mounted" rebalanceShares yes
unmounted /mnt/user0
mk cache sh/f.txt
planned 'shareUseCache="no"\nshareCachePool=""' ""
skipped /mnt/user0
holds cache sh sh/f.txt
holds user0

begin "three shares on two pools not mounted, in a run: one line for each pool in its notice, and each share skipped" \
    movingThreshold 0 freeingThreshold 0
# shellcheck disable=SC2034 # read by age_mover's unraid_notify, as in a run
TOTALS_DUE=yes
unmounted /mnt/cache /mnt/other
mkdir -p "$T/shares"
printf '%b\n' "$yes1" >"$T/shares/sh2.cfg"
printf '%b\n' 'shareUseCache="yes"\nshareCachePool="other"' >"$T/shares/sh3.cfg"
mk cache sh/f.txt sh2/g.txt
planned "$yes1" ""
check "the planning log's lines on pools not mounted" "$(printf '%s\n' /mnt/cache /mnt/cache /mnt/other)" \
    "$(grep -o '/mnt/[a-z0-9]* is not mounted' "$T/plan.log" | cut -d' ' -f1)"
ELAPSED_TIME=' 1 sec' reportTotals
notices "$(notice_text warning 'No files moved or synchronized in 1 sec. 2 problems.' "• $(line_of /mnt/cache)" "• $(line_of /mnt/other)" '' "$DETAILS")"
holds cache sh sh/f.txt sh2 sh2/g.txt
rm -f "$T/shares/sh2.cfg" "$T/shares/sh3.cfg"

# the global last sync date covers every share that synchronizes without its own: a cache:yes share skipped would pass under it
for skipped in yes prefer; do
    begin "a run that skips a cache:$skipped share on a pool not mounted, while another share syncs: the last sync date $([ $skipped = yes ] && echo 'stays, and the log says so' || echo moves)" \
        synchronizeCache yes movingThreshold 100 freeingThreshold 0
    # shellcheck disable=SC2034 # read by the planner, as start() finds the record usable
    SYNC_RECORD_OK=yes
    unmounted /mnt/other
    mkdir -p "$T/shares"
    printf '%b\n' "$yes1" >"$T/shares/sh2.cfg"
    mk cache sh2/a.txt
    if [ $skipped = yes ]; then cfg=$yes1'\nshareCachePool2="other"'; else cfg='shareUseCache="prefer"\nshareCachePool="other"'; fi
    planned "$cfg" "sync from primary|/mnt/cache|/mnt/user0|sh2/a.txt"
    skipped /mnt/other
    array_is sh2 sh2/a.txt
    if [ $skipped = yes ]; then
        counter SYNCFAILED 1
        log_lacks 'Set last sync date'
        log_has 'Last sync date not set: this run left a file or a share out (see above). Until a run sets it, each run synchronizes again the files changed since the last sync date logged at its start; rsync copies only those whose size or modification time differs.'
    else
        counter SYNCFAILED 0
        log_has "Set last sync date in $T/cfg"
        log_lacks 'Last sync date not set'
    fi
    rm -f "$T/shares/sh2.cfg"
done

begin "a share whose pools are mounted again is planned as before, and gives no notice" movingThreshold 0 freeingThreshold 0
mk cache sh/f.txt
planned "$yes1" "move from primary|/mnt/cache|/mnt/user0|sh/f.txt"
plan_log_lacks 'is not mounted'
notices ""

finish
