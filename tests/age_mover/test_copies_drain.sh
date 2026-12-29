#!/bin/bash
# shellcheck disable=SC2034,SC2086 # settings read by age_mover's functions; KEEP is several words
# The synchronized copies that nothing sends to their share any more: which of them a run removes, and which it keeps. The real
# command, on Unraid's paths.
. "$(dirname "$0")/lib.sh"
. "$HERE/record_lib.sh"
. "$HERE/copies_lib.sh"
. "$HERE/run_lib.sh"
# more than a run removes at once unless Remove stale copies is on Run once
TWELVE=$(printf 'sh/%s.txt ' {01..12})

# set_to <key> <value>: a setting of the plugin, from the next run on
set_to() { sed -i "s/^$1=.*/$1=\"$2\"/" "$CFG"; }
# storages <mode> [secondary]: share sh's own settings
storages() { printf '%s\n' "shareUseCache=\"$1\"" 'shareCachePool="cache"' "shareCachePool2=\"${2-}\"" >/boot/config/shares/sh.cfg; }
# copies_left [file]...: exactly these copies of share sh are out of it
copies_left() { check "the copies left: ${*:-none}" "$*" "$(cd "/mnt/disk1/$OUT/sh" 2>/dev/null && printf '%s\n' * | grep -vx '\*' | paste -sd' ')"; }
# noticed <text>, or none: the run's notice has a line that starts with it
noticed() {
    if [ "$1" = none ]; then check "no notice of copies" "" "$(grep -F 'copies of files' "$NOTIFY_LOG")"; else
        check "the notice says: $1" 1 "$(grep -cF -- "• $1" "$NOTIFY_LOG")"
    fi
}
# moved_by_unraid: every file of the share is on the array, as Unraid's own mover leaves it
moved_by_unraid() { mv /mnt/cache/sh/* /mnt/disk1/sh/; }

synced "with Synchronize off, a deleted file's copy goes and the others stay, which the log says" $KEEP
set_to synchronizeCache no
rm /mnt/cache/sh/a.txt
started
copies_left b.txt
noticed '1 copies of files gone from Primary removed'
log_has "[sh] 1 synchronized copies on user0 stay until their files are moved or deleted, as the share does not synchronize there any more. Remove stale copies on Secondary set to Run once removes them"

FILES=$TWELVE synced "files Unraid's mover moved leave no copy, however many" $KEEP
moved_by_unraid
started
copies_left
check "the files are on the array" 12 "$(tree disk1/sh | wc -l)"
noticed '12 copies of files gone from Primary removed'

FILES=$TWELVE synced "files Unraid's mover moved with their share's folder leave no copy" $KEEP
moved_by_unraid
rmdir /mnt/cache/sh
started
copies_left
check "the files are on the array" 12 "$(tree disk1/sh | wc -l)"

FILES=$TWELVE synced "files deleted while the array holds other versions of them keep their copies until Run once" $KEEP
for f in $TWELVE; do echo older >"/mnt/disk1/$f"; done
rm /mnt/cache/sh/*
started
copies_left {01..12}.txt
noticed '12 copies of files gone from Primary not removed'

synced "a file that cannot be read keeps its copy, though the array holds one like it" $KEEP
moved_by_unraid
# shellcheck disable=SC2016
standin stat 'case " $* " in *" /mnt/cache/sh/a.txt "*) echo "stat: cannot stat '"'/mnt/cache/sh/a.txt'"': Input/output error" >&2; exit 1 ;; esac'
started
copies_left a.txt
log_has "Warning: kept \"/mnt/disk1/$OUT/sh/a.txt\", as its file cannot be checked"

synced "files on another pool, and no folder of their share on Primary, keep their copies while it synchronizes" $KEEP
: >/boot/config/pools/other.cfg
mkdir -p /mnt/other
mv /mnt/cache/sh /mnt/other/
started
copies_left a.txt b.txt

synced "files on a new Secondary that is not mounted keep their copies on the old one, also with Run once" $KEEP
storages yes other
: >/boot/config/pools/other.cfg
mkdir -p "$T/away" /mnt/other
mv /mnt/cache/sh "$T/away/"
unmounted /mnt/other
set_to removeStaleCopies run-once
started
copies_left a.txt b.txt
rm -r "$T/away"

synced "a deleted share leaves no copy" $KEEP
rm -r /mnt/cache/sh /mnt/disk1/sh /boot/config/shares/sh.cfg
started
copies_left
noticed '2 copies of files gone from Primary removed'

FILES=$TWELVE synced "a deleted share of many files keeps its copies until Run once" $KEEP
rm -r /mnt/cache/sh /mnt/disk1/sh /boot/config/shares/sh.cfg
started
copies_left {01..12}.txt
noticed '12 copies of files gone from Primary not removed'
set_to removeStaleCopies run-once
started
copies_left
noticed '12 copies of files gone from Primary removed'

# takes the time of the pool's root out of the share's line
NO_ROOT='s#^(cache[|][^|]*[|])[^|]*([|]user0/sh)$#\1\2#'
# root_born <time>: the pool's root says that birth time
# shellcheck disable=SC2016
root_born() { standin stat '[ "$*" != "-c %.9W /mnt/cache" ] || { echo '"$1"'; exit; }'; }

for how in "removed from the server" "not mounted" "made anew" "an older one given its name"; do
    synced "a deleted share whose pool is $how keeps its copies, also with Run once" $KEEP
    rm -r /mnt/cache /mnt/disk1/sh /boot/config/shares/sh.cfg
    case $how in
    "removed from the server") rm /boot/config/pools/cache.cfg ;;
    "not mounted") unmounted /mnt/cache ;;
    "made anew") mkdir /mnt/cache ;;
    *) mkdir /mnt/cache && root_born 1000000000.000000000 ;;
    esac
    set_to removeStaleCopies run-once
    started
    copies_left a.txt b.txt
    noticed none
done

synced "a deleted share recorded by a version that did not note its pool's root keeps its copies, which the log says" $KEEP
sed -i -E "$NO_ROOT" "$SYNC_RECORD"
rm -r /mnt/cache/sh /mnt/disk1/sh /boot/config/shares/sh.cfg
set_to removeStaleCopies run-once
started
copies_left a.txt b.txt
log_count 1 '[sh] its synchronized copies in "/mnt/disk1/'"$OUT"'/sh" are kept: this run cannot tell that "/mnt/cache" is there and still the pool they were synchronized from'

for files in "" "$TWELVE"; do
    FILES=$files synced "a pool made anew from a snapshot older than ${files:+many }files of a share keeps their copies, as the share's files" $KEEP
    inside=$(tree cache/sh | head -1)
    find /mnt/cache/sh -type f ! -name "$inside" -delete
    root_born 9000000000.000000000
    started
    check "the files not in it are in the share" "$(tree cache/sh "disk1/$OUT/sh" | sort -u)" "$inside"
    check "on the array" "$(printf '%s\n' ${files:-sh/a.txt sh/b.txt} | sed 's#^sh/##' | grep -vxF "$inside")" "$(tree disk1/sh)"
done

synced "a file as an older snapshot has it does not replace the newer copy" $KEEP
echo old >/mnt/cache/sh/a.txt && touch -d @1500000000 /mnt/cache/sh/a.txt
root_born 9000000000.000000000
started
content_is /mnt/disk1/sh/a.txt x

for what in "the share's folder" "its files"; do
    synced "a repair of the file system that puts $what in lost+found leaves their copies until Run once" $KEEP
    mkdir /mnt/cache/lost+found
    if [ "$what" = "its files" ]; then mv /mnt/cache/sh/* /mnt/cache/lost+found/; else mv /mnt/cache/sh /mnt/cache/lost+found/131; fi
    started
    copies_left a.txt b.txt
    noticed '2 copies of files gone from Primary not removed'
    log_has 'and "/mnt/cache/lost+found" holds what a repair of the file system put there, maybe these files'
    set_to removeStaleCopies run-once
    started
    copies_left
done

synced "misplaced files that a run moves to the array, as their share is on it alone since, leave no copy" $KEEP
storages no
set_to rebalanceShares yes
started
check "its files are on the array" "a.txt b.txt" "$(tree disk1/sh | paste -sd' ')"
copies_left

synced "a file on the share's new Secondary leaves no copy on the old one, and one still on Primary keeps its own" $KEEP
storages yes other
: >/boot/config/pools/other.cfg
mkdir -p /mnt/other/sh
mv /mnt/cache/sh/a.txt /mnt/other/sh/
started
copies_left b.txt

synced "a new Secondary that goes away while its files' old copies are removed ends that" $KEEP
storages yes other
: >/boot/config/pools/other.cfg
mkdir -p /mnt/other
mv /mnt/cache/sh /mnt/other/
mkdir /mnt/cache/sh
# shellcheck disable=SC2016
standin rm '[[ "$*" != */'"$OUT"'/sh/* ]] || mv /mnt/other/sh '"$T/taken"
started
rm "$T/bin/rm" && hash -r
check "the copies left" 1 "$(tree "disk1/$OUT/sh" | wc -l)"
rm -r "$T/taken"

synced "a deleted file's copy on a Secondary not mounted, once the share synchronizes no more, goes when it is mounted again" $KEEP
storages yes other
: >/boot/config/pools/other.cfg
mkdir -p /mnt/other
started
check "each has a copy there" "a.txt b.txt" "$(tree "other/$OUT/sh" | paste -sd' ')"
set_to synchronizeCache no
rm /mnt/cache/sh/a.txt
mv /mnt/other "$T/away"
unmounted /mnt/other
started
mv "$T/away" /mnt/other
echo /mnt/other >>"$T/mounts"
started
check "the copies left there" b.txt "$(tree "other/$OUT/sh" | paste -sd' ')"

for secondary in "" other; do
    synced "a file that a run moves to ${secondary:-the array} once Synchronize is off leaves no copy" $KEEP
    storages yes $secondary
    : >/boot/config/pools/other.cfg
    mkdir -p /mnt/other
    set_to synchronizeCache no
    set_to movingThreshold 0
    set_to freeingThreshold 0
    started
    check "its files moved" "a.txt b.txt" "$(tree "${secondary:-disk1}/sh" | paste -sd' ')"
    copies_left
done

synced "the run before Unraid's move removes no copy of a deleted file" $KEEP
rm /mnt/cache/sh/a.txt
started 0 "" movesynced
check "it moved the other" b.txt "$(tree disk1/sh)"
copies_left a.txt

synced "a share on its pool alone since keeps its copies until Run once, which leaves its files" $KEEP
storages only
started
copies_left a.txt b.txt
noticed none
log_has '[sh] 2 synchronized copies on user0 stay'
set_to removeStaleCopies run-once
started
copies_left
noticed none
log_has "Removed \"/mnt/disk1/$OUT/sh/a.txt\", a copy of [sh], which does not synchronize there any more"
check "the files stay" "a.txt b.txt" "$(tree cache/sh | paste -sd' ')"

synced "a pool that goes away while Run once removes the copies of a share that synchronizes no more ends that" $KEEP
storages only
set_to removeStaleCopies run-once
# shellcheck disable=SC2016
standin rm '[[ "$*" != */'"$OUT"'/sh/* ]] || mv /mnt/cache/sh '"$T/taken"
started
rm "$T/bin/rm" && hash -r
check "the copies left" 1 "$(tree "disk1/$OUT/sh" | wc -l)"
rm -r "$T/taken"

synced "a share this run cannot read keeps its copies, also with Run once" $KEEP
storages maybe
set_to removeStaleCopies run-once
rm /mnt/cache/sh/a.txt
started
copies_left a.txt b.txt

synced "every synchronized file deleted, their copies go as those of some do" $KEEP
rm /mnt/cache/sh/*
started
copies_left
log_lacks 'none of the files recorded as synchronized'
noticed '2 copies of files gone from Primary removed'

synced "a file deleted with its share's folder, which a new file made anew, stays deleted" $KEEP
rm -r /mnt/cache/sh
sleep 0.1
mk cache sh/new.txt
started
check "the share's folder on the array" "" "$(tree disk1/sh)"
copies_left new.txt

# line_is_now: the share's line names its folder there now, and its pool's root
line_is_now() {
    check "the share's line" "cache|$(stat -c %.9W /mnt/cache/sh)|$(stat -c %.9W /mnt/cache)|user0/sh" "$(grep '[|]user0/sh$' "$SYNC_RECORD")"
}
synced "the share's line in the record gets the pool's root when an older version wrote it, and its folder made anew" $KEEP
line_is_now
sed -i -E "$NO_ROOT" "$SYNC_RECORD"
started
line_is_now
rm -r /mnt/cache/sh
sleep 0.1
mk cache sh/new.txt
started
line_is_now

synced "with no birth times, as on ReiserFS, a deleted share keeps its copies" $KEEP
rm -r /mnt/cache/sh /mnt/disk1/sh /boot/config/shares/sh.cfg
# shellcheck disable=SC2016
standin stat '[ "$1 $2" != "-c %.9W" ] || { echo 0.000000000; exit; }'
started
copies_left a.txt b.txt

synced "with Remove stale copies on No, the copies of a deleted share stay" $KEEP removeStaleCopies no
rm -r /mnt/cache/sh /mnt/disk1/sh /boot/config/shares/sh.cfg
started
copies_left a.txt b.txt

synced "with Remove stale copies on No, the log does not say that the copies of a share that synchronizes no more go" $KEEP removeStaleCopies no
storages only
started
copies_left a.txt b.txt
log_lacks 'synchronized copies on user0 stay'

synced "Test Mode names what would go and removes nothing" $KEEP
moved_by_unraid
set_to testmode yes
started
copies_left a.txt b.txt
log_has "TEST MODE: Would remove \"/mnt/disk1/$OUT/sh/a.txt\""
storages only
mv /mnt/disk1/sh/* /mnt/cache/sh/
set_to removeStaleCopies run-once
started
copies_left a.txt b.txt
log_has "TEST MODE: Would remove \"/mnt/disk1/$OUT/sh/a.txt\", a copy of [sh], which does not synchronize there any more"

synced "with Synchronize off, a copy an older version left in the share stays in it, and nothing is said of it" $KEEP
mv /mnt/disk1/$OUT/sh/*.txt /mnt/disk1/sh/
rm /mnt/cache/sh/a.txt
set_to synchronizeCache no
started
check "the share's folder on the array" "a.txt b.txt" "$(tree disk1/sh | paste -sd' ')"
noticed none
log_lacks 'synchronized copies on user0 stay'

for due in 95 0; do
    synced "a file Unraid's mover moved is not replaced by a new one at its name on Primary (moving threshold $due)" $KEEP
    echo first >/mnt/cache/sh/a.txt && started
    moved_by_unraid
    echo 'a new, longer file' >/mnt/cache/sh/a.txt
    set_to movingThreshold $due
    set_to freeingThreshold $due
    started
    log_has ': something else is already at "/mnt/user0/sh/a.txt"'
    started
    content_is /mnt/disk1/sh/a.txt first
    content_is /mnt/cache/sh/a.txt 'a new, longer file'
done

synced "nor by a folder at its name on Primary" $KEEP
echo first >/mnt/cache/sh/a.txt && started
moved_by_unraid
mk cache sh/a.txt/in.txt
for run in 1 2 3; do
    started
    content_is /mnt/disk1/sh/a.txt first
    log_has 'Not synchronized: something else is already at "/mnt/user0/sh/a.txt"'
done

synced "a copy an older version left in the share makes way for a folder at its name on Primary" $KEEP
mv /mnt/disk1/$OUT/sh/a.txt /mnt/disk1/sh/
rm /mnt/cache/sh/a.txt
mk cache sh/a.txt/in.txt
started
started
check "the copies, and the folder" "a.txt a.txt/in.txt b.txt" "$(tree "disk1/$OUT/sh" | paste -sd' ')"
check "no file in the share on the array" "" "$(find /mnt/disk1/sh ! -type d)"

rm -rf "${ROOTS[@]}" /mnt/user /boot/config /boot/ca.mover.tuning /var/local/emhttp /usr/local/emhttp/state /etc/unraid-version \
    "${SYNC_RECORD%/*}"
finish
