#!/bin/bash
# shellcheck disable=SC2034 # the settings set here are read by age_mover's functions
# Sourced after copies_lib.sh by the tests that start the real age_mover on Unraid's paths; /mnt/user is a link to the one
# storage the shares show.
unraid_paths
printf '#!/bin/bash\n:\n' >"$T/bin/logger" && chmod 755 "$T/bin/logger"
echo 'version="7.2.0"' >/etc/unraid-version
export MOVER_RUN_METHOD=cron
SYNC_RECORD=$(sed -n 's/^SYNC_RECORD="\(.*\)"$/\1/p' "$AM")

# lost <case> [key value]...: share sh, whose pool was removed from the server: the shares show what disk1 holds
lost() {
    share "$1" yes loggingFolder "$T/logs" "${@:2}"
    rm -rf /mnt/cache /mnt/user /boot/config/pools/*.cfg /boot/ca.mover.tuning "$T/logs" "${SYNC_RECORD%/*}" "$NOTIFY_LOG" "$NOTIFY_LOG.links" \
        /var/run/moversoft.stop
    together
    mkdir -m 700 "${SYNC_RECORD%/*}"
    mkdir -p /mnt/disk1/sh
    shown_from disk1
    echo /mnt/user >>"$T/mounts"
}

# started [exit status] [apart] [command]: a run (start) as the shares are, its log in MOVER_LOG and its notices in NOTIFY_LOG;
# apart: no array. ARRAY: the one disk the array shows and new files go to
started() {
    rm -rf "$NOTIFY_LOG" /mnt/user0
    [ "${2-}" = apart ] || ln -s "${ARRAY:-disk1}" /mnt/user0
    (cd "$T/cwd" && exec bash "$AM" "${3:-start}") >"$T/out" 2>"$T/err"
    check "the run exited ${1:-0}" "${1:-0}" "$?"
    cat "$T/out" >"$MOVER_LOG"
}

# nothing is due: a run synchronizes and moves none
KEEP='synchronizeCache yes movingThreshold 95 freeingThreshold 95'
# synced <case> [key value]...: share sh, its files (FILES, or two) synchronized from the pool by a real run, their copies out of
# the share
synced() {
    lost "$@"
    : >/boot/config/pools/cache.cfg
    # shellcheck disable=SC2086
    mk cache ${FILES:-sh/a.txt sh/b.txt}
    rm /mnt/user && shown_from cache
    started
    check "each copy is out of the share" "$(tree cache/sh)" "$(tree "disk1/$OUT/sh")"
}
