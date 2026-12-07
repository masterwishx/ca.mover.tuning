#!/bin/bash
# The settings page's read of a share override (perShareMover.php's mt_override_sync) against age_mover's (cfg.sh's
# overrideActive and cfg_read) on the same hand-edited files: both must give each case's Synchronize. Needs php.
# Also: each file a page includes starts at <?, as php-fpm prints anything before it (even a #! line the CLI skips).
cd "$(dirname "$0")/../.." || exit 2
PLUGIN=source/ca.mover.tuning/usr/local/emhttp/plugins/ca.mover.tuning
command -v php >/dev/null || { echo "test_override_sync.sh: php is missing" >&2; exit 2; }
. "$PLUGIN/cfg.sh" || exit 2
T=$(mktemp -d) || exit 2
trap 'rm -rf "$T"' EXIT
CHECKS=0 FAILS=0
# sync <case> <override text, printf %b; - for no file> <want>: want is the share's own Synchronize, '' to follow the global one
sync() {
    local am page
    rm -f "$T/sh.cfg"
    [ "$2" = - ] || printf '%b' "$2" >"$T/sh.cfg"
    am=$(overrideActive "$T/sh.cfg" && cfg_read "$T/sh.cfg" synchronizeCache)
    # Unraid's PHP opens <? files; a stock php.ini may not
    page=$(php -d short_open_tag=1 -r 'require $argv[1]; echo mt_override_sync($argv[2]);' "$PLUGIN/perShareMover.php" "$T/sh.cfg" 2>&1)
    for side in "age_mover:$am" "page:$page"; do
        CHECKS=$((CHECKS + 1))
        if [ "${side#*:}" = "$3" ]; then
            echo "ok - $1: ${side%%:*} reads [$3]"
        else
            FAILS=$((FAILS + 1))
            echo "not ok - $1: ${side%%:*} reads [${side#*:}], wanted [$3]"
        fi
    done
}
sync 'as the share page writes it' 'moverOverride="yes"\nsynchronizeCache="yes"\n' yes
sync 'its own No' 'moverOverride="yes"\nsynchronizeCache="no"\n' no
sync 'Use global' 'moverOverride="yes"\nsynchronizeCache=""\n' ''
sync 'a value of only spaces' 'moverOverride="yes"\nsynchronizeCache=" "\n' ''
sync 'the override off' 'moverOverride="no"\nsynchronizeCache="yes"\n' ''
sync 'no override file' - ''
sync 'spaces around the keys' 'moverOverride = "yes"\n\tsynchronizeCache = "yes"\n' yes
sync 'a BOM before the first key' '\xef\xbb\xbfmoverOverride="yes"\nsynchronizeCache="yes"\n' yes
sync 'the last of two Synchronize lines' 'moverOverride="yes"\nsynchronizeCache="no"\nsynchronizeCache="yes"\n' yes
sync 'the last of two override lines' 'moverOverride="yes"\nmoverOverride="no"\nsynchronizeCache="yes"\n' ''
sync 'CRLF line ends' 'moverOverride="yes"\r\nsynchronizeCache="yes"\r\n' yes
sync 'spaces around the quotes' 'moverOverride="yes"\nsynchronizeCache= "yes" \n' yes
sync 'unquoted values' 'moverOverride=yes\nsynchronizeCache=yes\n' yes
sync 'a last line without its newline' 'moverOverride="yes"\nsynchronizeCache="yes"' yes
sync 'a comment after the value' 'moverOverride="yes"\nsynchronizeCache="yes" ; mine\n' 'yes" ; mine'
sync 'a Synchronize key with brackets' 'moverOverride="yes"\nsynchronizeCache[]="yes"\n' ''
sync 'lines a PHP ini parser refuses' 'moverOverride="yes"\n[x\nfoo(bar)="x"\nnull=1\nsynchronizeCache="yes"\n' yes
sync 'a form feed after the value' 'moverOverride="yes"\nsynchronizeCache="yes"\f\n' yes
sync 'an = in the value' 'moverOverride="yes"\nsynchronizeCache="yes=no"\n' 'yes=no'
# left_out <case> [no]: the run leaves the share out (age_mover's createFilteredFilelist, by overrideUnusable), so the page
# counts it neither way; no: the run keeps it, by the override as it reads
left_out() {
    local side want
    CHECKS=$((CHECKS + 2))
    for side in "age_mover:$([ -n "$(overrideUnusable "$T/sh.cfg")" ] && echo 'leaves it out' || echo 'keeps it')" \
        "page:$(php -d short_open_tag=1 -r 'require $argv[1]; var_export(mt_override_sync($argv[2]));' "$PLUGIN/perShareMover.php" "$T/sh.cfg" 2>&1)"; do
        if [ "${2:-}" = no ]; then
            want=$([ "${side%%:*}" = page ] && echo "''" || echo 'keeps it')
        else
            want=$([ "${side%%:*}" = page ] && echo NULL || echo 'leaves it out')
        fi
        if [ "${side#*:}" = "$want" ]; then
            echo "ok - $1: ${side%%:*} reads [$want]"
        else
            FAILS=$((FAILS + 1))
            echo "not ok - $1: ${side%%:*} reads [${side#*:}], wanted [$want]"
        fi
    done
}
# EIO, Linux only
if [ -e /proc/self/mem ]; then
    ln -sfn /proc/self/mem "$T/sh.cfg"
    left_out 'an override that cannot be read'
fi
rm -f "$T/sh.cfg" && : >"$T/sh.cfg"
left_out 'an empty override'
head -c 4096 /dev/zero >"$T/sh.cfg"
left_out 'an override of NUL bytes, as a crash during a write can leave'
rm -f "$T/sh.cfg"
left_out 'no override' no
printf 'moverOverride="no"\n' >"$T/sh.cfg"
left_out 'an override turned off' no
INCLUDES=$(sed -nE "s#.*(require|include)(_once)?[ (]*['\"]/usr/local/emhttp/plugins/ca.mover.tuning/([^'\"]+)['\"].*#\3#p" "$PLUGIN"/*.page | sort -u)
[ -n "$INCLUDES" ] || { echo "not ok - no page include found to check"; FAILS=$((FAILS + 1)); }
for inc in $INCLUDES; do
    CHECKS=$((CHECKS + 1))
    if [ -f "$PLUGIN/$inc" ] && [ "$(head -c 2 "$PLUGIN/$inc")" = '<?' ]; then
        echo "ok - $inc, which a page includes, starts at <?"
    else
        FAILS=$((FAILS + 1))
        echo "not ok - $inc, which a page includes, is missing or has text before <?"
    fi
done
echo "# test_override_sync.sh: $((CHECKS - FAILS)) of $CHECKS checks passed"
[ "$FAILS" = 0 ]
