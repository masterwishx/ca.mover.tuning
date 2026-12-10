#!/bin/bash
# Runs every test_*.sh with debug logging off, then on. Without AGE_MOVER_TEST=1 it starts a container first (CI sets it):
# the tests delete folders under /mnt, so set it only inside a throwaway container.
HERE=$(cd "$(dirname "$0")" && pwd)
if [ "${AGE_MOVER_TEST:-}" != 1 ]; then
    # mirrors CI's job container: PID 1 must reap no orphan (no --init), or a test can pass here and fail in CI
    # sleep's limit ends a container run.sh did not stop (run.sh killed, or interrupted inside docker run); --rm removes it
    c=
    trap '[ -z "$c" ] || docker kill "$c" >/dev/null' EXIT
    c=$(docker run -d --rm -v "$(cd "$HERE/../.." && pwd):/src:ro" "${AGE_MOVER_IMAGE:-debian:bookworm-slim}" \
        sleep 7200) || exit 2
    docker exec -e AGE_MOVER_TEST=1 "$c" bash /src/tests/age_mover/run.sh
    exit
fi
# packages go in only inside a container: AGE_MOVER_TEST=1 on a host must not change its packages
[ -e /.dockerenv ] || { echo "run.sh: AGE_MOVER_TEST=1 is set outside a container" >&2; exit 2; }
for c in rsync fuser pgrep gawk runuser useradd xmllint setfattr locale-gen; do
    command -v "$c" >/dev/null && continue
    apt-get update -qq && apt-get install -y -qq --no-install-recommends rsync gawk psmisc procps util-linux passwd libxml2-utils attr locales >/dev/null || exit 2
    break
done
# test_age.sh sorts in a locale that sorts without regard to case
locale -a | grep -qx en_US.utf8 || { sed -i 's/^# *\(en_US.UTF-8 UTF-8\)/\1/' /etc/locale.gen && locale-gen >/dev/null; } || exit 2
# Unraid's awk is gawk; Debian's default mawk would test other awk behaviour
awk --version 2>/dev/null | grep -q '^GNU Awk' || { echo "awk is not GNU awk" >&2; exit 2; }
rc=0
for debug in 0 2; do
    for t in "$HERE"/test_*.sh; do
        echo "# $(basename "$t"), debug logging $([ "$debug" = 2 ] && echo on || echo off)"
        AGE_MOVER_DEBUG=$debug bash "$t" || rc=1
    done
done
exit $rc
