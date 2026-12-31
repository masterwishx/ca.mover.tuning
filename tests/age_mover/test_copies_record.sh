#!/bin/bash
# shellcheck disable=SC2034,SC2086 # settings read by age_mover's functions; KEEP is several words
# The synchronized copies out of their shares when the record does not name them, as after a power cut or an install anew, and when
# Unraid empties their disk. The real command, on Unraid's paths.
. "$(dirname "$0")/lib.sh"
. "$HERE/record_lib.sh"
. "$HERE/copies_lib.sh"
. "$HERE/run_lib.sh"
FLASH=$(sed -n 's/^SYNC_RECORD_FLASH="\(.*\)"$/\1/p' "$AM")
[ -n "$FLASH" ] || { echo "test_copies_record.sh: no SYNC_RECORD_FLASH read from $AM" >&2; exit 2; }

set_to() { sed -i "s#^$1=.*#$1=\"$2\"#" "$CFG"; }
# copies <disk> [file]...: exactly these copies of share sh are out of it on that disk
copies() { check "the copies on $1: ${*:2}" "$( (($# > 1)) && printf '%s\n' "${@:2}" | LC_ALL=C sort)" "$(tree "$1/$OUT/sh")"; }
# in_share <disk> [file]...: exactly these files of share sh are in the share there
in_share() { check "in the share on $1: ${*:2}" "$( (($# > 1)) && printf '%s\n' "${@:2}" | LC_ALL=C sort)" "$(tree "$1/sh")"; }
# restarted [file]...: the record in RAM is gone, and its copy on the flash drive, which every run here made, lacks these files
restarted() {
    local f
    [ -s "$FLASH" ] || { echo "restarted: no $FLASH" >&2; exit 2; }
    rm -r "${SYNC_RECORD%/*}"
    gzip -dc "$FLASH" >"$T/record.flash"
    for f; do grep -vF "|user0/sh/$f" "$T/record.flash" >"$T/record.less" && mv "$T/record.less" "$T/record.flash"; done
    gzip -c "$T/record.flash" >"$FLASH"
}
# forgotten: no record anywhere, as after an uninstall
forgotten() { rm -r "${SYNC_RECORD%/*}" "${FLASH%/*}"; }
# aged: the files are older than the last sync, so a run picks one only for what the record says of it
aged() { find /mnt/cache/sh -type f -exec touch -d '2 days ago' {} + && started; }
found() { log_count 1 "The sync record starts anew or from its copy on the flash drive: added $1 synchronized copies that it does not name"; }

synced "a file synchronized after the record's last copy on the flash drive and deleted after a restart leaves no copy" $KEEP
restarted b.txt
rm /mnt/cache/sh/b.txt
started
found 1
copies disk1 a.txt
in_share disk1

for tool in rsync move; do
    synced "files a run moved ($tool) before a restart that brings back their record lines stay, and no notice asks to delete them" $KEEP movefilesTool "$tool"
    cp "$FLASH" "$T/record.before"
    set_to movingThreshold 0
    set_to freeingThreshold 0
    started
    in_share disk1 a.txt b.txt
    rm -r "${SYNC_RECORD%/*}" && cp "$T/record.before" "$FLASH"
    started
    in_share disk1 a.txt b.txt
    log_lacks 'delete this one too'
    log_count 2 'it changed since its sync or was put there after it'
    check "no notice of copies" "" "$(grep -F 'copies of files' "$NOTIFY_LOG")"
done

# cut_short: a run moves the files; the array stops after its first one, and what the flash drive holds then is all a restart leaves
cut_short() {
    rm -f "$T/flash.stop"
    set_to movingThreshold 0
    set_to freeingThreshold 0
    after_first_rsync "bash '$AM' saverecord >/dev/null 2>&1; cp '$FLASH' '$T/flash.stop' 2>/dev/null || :"
    started
    check "the array stop came during the run" no "$([ -e "$T/after_rsync" ] && echo yes || echo no)"
    rm "$T/bin/rsync"
    hash -r
    set_to movingThreshold 95
    set_to freeingThreshold 95
    rm -rf "${SYNC_RECORD%/*}" "$FLASH"
    [ ! -e "$T/flash.stop" ] || cp "$T/flash.stop" "$FLASH"
}

synced "a file a run moved before an array stop cut it short is synchronized again once it is back on Primary with its date" $KEEP logging no
aged
started 0 "" saverecord
[ -s "$FLASH" ] || { echo "no $FLASH before the stop" >&2; exit 2; }
cut_short
started
mkdir -p /mnt/cache/sh && mv /mnt/disk1/sh/a.txt /mnt/cache/sh/
started
copies disk1 a.txt

synced "a run that moved files has no copy of the record on the flash drive while it cleans up, and a new one at its end" $KEEP
started 0 "" saverecord
set_to movingThreshold 0
set_to freeingThreshold 0
# the clean-up reads the birth time of the share's folder last
standin stat "case \" \$* \" in *' %.9W -- /mnt/cache/sh '*) [ -e '$FLASH' ] && echo there || echo gone ;; esac >>'$T/flash.seen'"
started
rm "$T/bin/stat"
hash -r
check "the copy in the clean-up" gone "$(tail -n 1 "$T/flash.seen")"
check "the copy after the run names no moved file" "" "$(gzip -dc "$FLASH" 2>&1 | grep '\.txt$')"
rm "$T/flash.seen"

synced "copies an older version left in the share, whose files such a run moved, are in no notice" $KEEP
mv /mnt/disk1/$OUT/sh/*.txt /mnt/disk1/sh/
{
    grep '|user0/sh$' "$SYNC_RECORD"
    for f in a.txt b.txt; do echo "$(stat -c '%s|%.9Y|%.9Z' "/mnt/disk1/sh/$f")|user0/sh/$f"; done
} >"$T/rec" && cat "$T/rec" >"$SYNC_RECORD"
started 0 "" saverecord
cut_short
in_share disk1 a.txt b.txt
started
check "no notice of copies" "" "$(grep -F 'copies of files' "$NOTIFY_LOG")"
log_lacks 'delete this one too'

synced "a restart with a copy of the record that names every copy adds none" $KEEP
restarted
started
log_lacks 'The sync record starts anew'
copies disk1 a.txt b.txt

synced "names with the record's own separator, spaces and other letters" $KEEP
mkdir -p "/mnt/cache/sh/d e"
for f in 'p|i|p e.txt' $'tab\there.txt' 'd e/ü 100%.txt' '[x]*.txt'; do echo "$f" >"/mnt/cache/sh/$f"; done
started
restarted a.txt
grep -v '/sh/' "$T/record.flash" | gzip -c >"$FLASH"
rm "/mnt/cache/sh/p|i|p e.txt" $'/mnt/cache/sh/tab\there.txt' '/mnt/cache/sh/d e/ü 100%.txt' '/mnt/cache/sh/[x]*.txt'
started
found 6
copies disk1 a.txt b.txt

synced "with no record left, a file gone goes back into its share, an edited one is synchronized and the others stay as they are" $KEEP
echo more >/mnt/cache/sh/c.txt
aged
forgotten
rm /mnt/cache/sh/a.txt
echo 'edited since, and longer' >/mnt/cache/sh/b.txt
touch -d yesterday /mnt/cache/sh/b.txt
started
found 3
in_share disk1 a.txt
copies disk1 b.txt c.txt
content_is "/mnt/disk1/$OUT/sh/b.txt" 'edited since, and longer'
log_lacks 'something else is already at'
log_lacks 'Synchronizing  "/mnt/cache/./sh/c.txt"'
rm /mnt/cache/sh/c.txt
started
copies disk1 b.txt

synced "with no record left, the copy of a file that Unraid's mover moved goes" $KEEP
forgotten
mv /mnt/cache/sh/a.txt /mnt/disk1/sh/
started
in_share disk1 a.txt
copies disk1 b.txt

synced "with no record left, the copy stays while the file of its name on the array is another" $KEEP
forgotten
rm /mnt/cache/sh/a.txt
echo another >/mnt/disk1/sh/a.txt
started
content_is /mnt/disk1/sh/a.txt another
copies disk1 a.txt b.txt
ASIDE='synchronized copies stay in .mover_tuning_copies on their disk or pool: the share shows another file at the name of each'
log_count 1 "1 $ASIDE"
restarted
started
copies disk1 a.txt b.txt

synced "a pool made anew: a copy at whose name the array has another file stays, also after a restart; one another pool has goes back" $KEEP
: >/boot/config/pools/fast.cfg
mkdir -p /mnt/fast/sh && echo /mnt/fast >>"$T/mounts"
echo another >/mnt/fast/sh/b.txt
rm -r /mnt/cache/sh && mkdir /mnt/cache/sh
# shellcheck disable=SC2016
standin stat '[ "$*" != "-c %.9W /mnt/cache" ] || { echo 9000000000.000000000; exit; }'
echo another >/mnt/disk1/sh/a.txt
started
content_is /mnt/disk1/sh/a.txt another
content_is "/mnt/disk1/$OUT/sh/a.txt" x
log_count 1 "[sh] 1 $ASIDE"
in_share disk1 a.txt b.txt
gzip -c "$SYNC_RECORD" >"$FLASH"
restarted
started
copies disk1 a.txt
rm -r "$T/bin/stat" /mnt/fast
hash -r

synced "with no record left, a file edited on another pool the share has keeps its copy out of the share until it is gone" $KEEP
forgotten
: >/boot/config/pools/fast.cfg
mkdir -p /mnt/fast/sh && echo /mnt/fast >>"$T/mounts"
rm /mnt/cache/sh/a.txt
echo 'edited there' >/mnt/fast/sh/a.txt
started
in_share disk1
copies disk1 a.txt b.txt
rm /mnt/fast/sh/a.txt
started
copies disk1 b.txt
rm -rf /mnt/fast

synced "Test Mode uses up nothing of it" $KEEP
restarted b.txt
rm /mnt/cache/sh/b.txt
set_to testmode yes
started
copies disk1 a.txt b.txt
set_to testmode no
started
copies disk1 a.txt

synced "a record's copy that does not decompress" $KEEP
restarted
echo broken >"$FLASH"
rm /mnt/cache/sh/a.txt
started
log_has 'does not decompress'
found 2
in_share disk1 a.txt
copies disk1 b.txt

for use in deleted off; do
    synced "with no record left, a share $use since keeps its copies, which each run's log says" $KEEP removeStaleCopies run-once
    forgotten
    if [ $use = off ]; then set_to synchronizeCache no; else rm -r /mnt/cache/sh /mnt/disk1/sh /boot/config/shares/sh.cfg; fi
    for _ in 1 2; do
        started
        copies disk1 a.txt b.txt
        log_count 1 "[sh] its synchronized copies in \"/mnt/disk1/$OUT/sh\" are kept: the sync record does not say which pool they are from"
    done
done

synced "with no record left, copies on a pool" $KEEP
printf '%s\n' 'shareUseCache="yes"' 'shareCachePool="cache"' 'shareCachePool2="fast"' >/boot/config/shares/sh.cfg
: >/boot/config/pools/fast.cfg
mkdir -p /mnt/fast/sh && echo /mnt/fast >>"$T/mounts"
started
copies fast a.txt b.txt
forgotten
rm /mnt/cache/sh/a.txt
started
in_share fast a.txt
copies fast b.txt
rm -rf /mnt/fast

# emptied <case> [key value]...: share sh, synchronized to disk1, which Unraid then empties: new files go to disk2
emptied() {
    synced "$@"
    aged
    mkdir -p /mnt/disk2/sh
    echo 'shareUserEmptying="disk1"' >>/boot/config/share.cfg
}
still() { log_count "$1" "synchronized copies stay on disk1, in \"/mnt/disk1/$OUT\""; }

emptied "files whose copies are on a disk that Unraid empties are synchronized to another" $KEEP
ARRAY=disk2 started
copies disk1
copies disk2 a.txt b.txt
in_share disk1
in_share disk2
# back in the share on disk1, a real array's /mnt/user0 would show it, and Rsync leave it there as up to date
log_lacks '[sh] taking the synchronized copies that user0 still holds in the share out of it'
still 0
ARRAY=disk2 started
log_lacks 'Synchronizing  "'
rm /mnt/cache/sh/a.txt
ARRAY=disk2 started
copies disk2 b.txt

emptied "a copy that stays on a disk being emptied is counted" $KEEP removeStaleCopies no
rm /mnt/cache/sh/a.txt
ARRAY=disk2 started
copies disk1 a.txt
copies disk2 b.txt
still 1
check "a notice says so" 1 "$(grep -cF "• 1 synchronized copies still in \"/mnt/disk1/$OUT\": look through them before you format or remove that disk" "$NOTIFY_LOG")"

emptied "a file that is not synchronized while its copy's disk is emptied keeps its line in the record" $KEEP
echo /mnt/cache/sh/a.txt >"$T/ignored"
set_to filelistf yes
set_to filelistv "$T/ignored"
ARRAY=disk2 started
copies disk1 a.txt
rm /mnt/cache/sh/a.txt
ARRAY=disk2 started
copies disk1

emptied "Test Mode leaves the copies on a disk being emptied" $KEEP
set_to testmode yes
ARRAY=disk2 started
copies disk1 a.txt b.txt
copies disk2
log_has 'TEST MODE: Would Sync using rsync utility'

emptied "a file due to move goes to the array, also with its copy on a disk being emptied" $KEEP
set_to movingThreshold 0
set_to freeingThreshold 0
ARRAY=disk2 started
in_share disk2 a.txt b.txt
copies disk1
copies disk2
log_has 'Moving "/mnt/cache/./sh/a.txt"'

rm -rf "${ROOTS[@]}" /mnt/user /boot/config /boot/ca.mover.tuning /var/local/emhttp /usr/local/emhttp/state /etc/unraid-version "${SYNC_RECORD%/*}"
finish
