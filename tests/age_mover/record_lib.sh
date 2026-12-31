#!/bin/bash
# Sourced by test_sync_record.sh and test_stale_copies.sh after lib.sh: what both use (the /boot guard and ident.cfg,
# the planner and record helpers, an rm stand-in, the pool configs).
# the share loop's getMoverSettings reads Unraid's /boot/config/ident.cfg: a mount at /boot (Unraid's flash drive) refuses
if ! awk '$5 ~ "^/boot(/|$)" { exit 1 }' /proc/self/mountinfo; then
    echo "${0##*/} writes /boot/config and /boot is a mount here: start it with tests/age_mover/run.sh" >&2
    exit 2
fi
mkdir -p /boot/config
printf '%s\n' 'NAME="Tower"' 'timeZone="UTC"' >/boot/config/ident.cfg
# before every case's lastCacheSync, so the date rule alone syncs none of the files given it; nanoseconds as a real file has
OLD="2020-01-01 00:00:00.123456789"
MARK=1767323045

# plan [share/path]...: decideMoveActions on these /mnt/cache rows of share sh, which keeps them and syncs from MARK; RULES,
# TIME (each file's list time, as a change or access time), SHARESYNC (its own Synchronize) and SECONDARY (its
# secondary storage, user0) override the defaults; SYNCROWS replaces the share rows whole, as the share loop writes them
# shellcheck disable=SC2034 # the settings plan sets are read by decideMoveActions, sourced from funcs.sh
plan() {
    local p m s n i y
    FILTERED_FILELIST=$T/filtered HELD_FILELIST=$T/held overrideFlag=0
    : >"$HELD_FILELIST"
    {
        echo 'PRIMARYSTORAGENAME|SECONDARYSTORAGENAME|SHARENAME|SHAREUSECACHE|MODIFYTIME|PRIMARYSIZETHRESH|POOLUSED|FILESIZE|MTIME|NBLINKS|INODE|FILETYPE|FILEPATH'
        for p; do
            read -r m s n i < <(stat -c '%Y %s %h %d:%i' "/mnt/cache/$p")
            y=f
            [ ! -d "/mnt/cache/$p" ] || y=d
            printf 'cache|%s|sh|yes|%s|0|0|%s|%s|%s|%s|%s|/mnt/cache/%s\n' "${SECONDARY:-user0}" "${TIME:-$m}" "$s" "$m" "$n" "$i" "$y" "$p"
        done
    } >"$FILTERED_FILELIST"
    SHARE_PLAN_RULES=${RULES:-"sh|1|0|0|0|0|%T@"} SHARE_SYNC_SETTINGS=${SYNCROWS:-"${SHARESYNC:-$SYNCHRONIZECACHE}|$MARK|sh"$'\n'}
    decideMoveActions >/dev/null 2>"$T/plan.err"
    check "decideMoveActions wrote nothing on stderr" "" "$(cat "$T/plan.err")"
}
# actions <expected>: each row's action and path, as the planner wrote them
actions() {
    check "the planner's actions" "$1" "$(awk -F'|' 'NR > 1 { p = $15; for (i = 16; i <= NF; i++) p = p "|" $i; print $11 ": " p }' "$MOVER_ACTIONLIST")"
}
old() { local p; for p; do touch -d "$OLD" "/mnt/cache/$p"; done; }
# copy_of <share/path>...: a copy on /mnt/user0 as rsync --archive leaves one
copy_of() { local p; for p; do mkdir -p "/mnt/user0/${p%/*}" && cp -a "/mnt/cache/$p" "/mnt/user0/$p"; done; }
# line_of <share/path>: the record line of its copy on /mnt/user0 as stat sees it now
line_of() { printf '%s|user0/%s\n' "$(stat -c '%s|%.9Y|%.9Z' "/mnt/user0/$1")" "$1"; }
# recorded <key>...: exactly these keys of files in the record (a share's own line: origin)
recorded() {
    check "the record holds exactly${*:+ $*}" "$( (($#)) && printf '%s\n' "$@" | LC_ALL=C sort)" \
        "$(sed -E "s/$SYNC_RECORD_KEY//" "$SYNC_RECORD" 2>/dev/null | grep '/.*/' | LC_ALL=C sort)"
}
# flash_holds <key>...: the record's copy on the flash drive decompresses whole and holds exactly these keys of files
flash_holds() {
    check "the copy on the flash drive decompresses whole" yes "$(gzip -t "$SYNC_RECORD_FLASH" 2>/dev/null && echo yes || echo no)"
    check "the copy on the flash drive holds exactly${*:+ $*}" "$( (($#)) && printf '%s\n' "$@" | LC_ALL=C sort)" \
        "$(gzip -dc "$SYNC_RECORD_FLASH" 2>/dev/null | sed -E "s/$SYNC_RECORD_KEY//" | grep '/.*/' | LC_ALL=C sort)"
}
# origin [pool|birth time]: the record's own line of share sh on user0, the folder its copies came from; none by default
origin() {
    check "the record's line of sh: ${1:-none}" "${1:-}" \
        "$(sed -nE 's#^([^|]*[|][^|]*)[|][^|]*[|]user0/sh$#\1#p' "$SYNC_RECORD" 2>/dev/null)"
}
# on_flash: the copy's folder on the flash drive, which a run makes with its first copy
on_flash() { mkdir -p "${SYNC_RECORD_FLASH%/*}"; }
# a stand-in rm that cannot remove the copy, as on a flash drive gone read-only
mkdir -p "$T/keepflash"
printf '#!/bin/sh\ncase "$*" in *%s*) exit 1 ;; esac\nexec %q "$@"\n' "$SYNC_RECORD_FLASH" "$(command -v rm)" >"$T/keepflash/rm"
chmod 755 "$T/keepflash/rm"
# the pools as Unraid configures them: the shares' primary and two others
mkdir -p "$POOLCFG_DIR" && touch "$POOLCFG_DIR"/cache.cfg "$POOLCFG_DIR"/other.cfg "$POOLCFG_DIR"/other2.cfg
