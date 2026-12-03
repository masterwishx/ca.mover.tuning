#!/bin/bash
# shellcheck disable=SC1091,SC2016 # cfg.sh is the plugin's own; the $ in PHP code and in the cases' config text is literal
# The pages' read of a config file (cfg.php's mt_cfg_file, mt_cfg_state) against age_mover's (cfg.sh's cfg_read, cfg_state)
# on hand-edited lines, and no other page or PHP file reading a plugin config with PHP's ini reader, which reads a bare yes as 1. Needs php.
cd "$(dirname "$0")/../.." || exit 2
PLUGIN=source/ca.mover.tuning/usr/local/emhttp/plugins/ca.mover.tuning
command -v php >/dev/null || { echo "test_cfg_read.sh: php is missing" >&2; exit 2; }
. "$PLUGIN/cfg.sh" || exit 2
T=$(mktemp -d) || exit 2
trap 'rm -rf "$T"' EXIT
CHECKS=0 FAILS=0
GET='require $argv[1]; $c = mt_cfg_file($argv[2]); echo is_array($c) ? ($c["k"] ?? "") : "(cannot be read)";'
STATE='require $argv[1]; echo mt_cfg_state(mt_cfg_file($argv[2]), $argv[2]);'
# GET on a settings page: Unraid 7.4.1 evalContent.php:17-33 runs the page's code under this handler (error_log lines
# left out), with error_reporting as Unraid's php.ini sets it
PAGE='error_reporting(22517); set_error_handler(function($severity, $message, $file, $line) {
    if (!(error_reporting() & $severity)) {
      return true;
    }
    $fatalErrors = E_ERROR | E_PARSE | E_CORE_ERROR | E_COMPILE_ERROR | E_USER_ERROR | E_RECOVERABLE_ERROR;
    if ($severity & $fatalErrors) {
      throw new ErrorException($message, 0, $severity, $file, $line);
    }
    return false;
  });'"$GET"
result() {
    CHECKS=$((CHECKS + 1))
    if [ "$2" = "$3" ]; then
        echo "ok - $1"
    else
        FAILS=$((FAILS + 1))
        echo "not ok - $1: read [$2], wanted [$3]"
    fi
}
# read_k <case> <file text, printf %b> <want>: what age_mover and the page must each read for key k
read_k() {
    printf '%b' "$2" >"$T/c.cfg"
    result "$1: age_mover" "$(cfg_read "$T/c.cfg" k)" "$3"
    result "$1: page" "$(php -r "$GET" "$PLUGIN/cfg.php" "$T/c.cfg" 2>&1)" "$3"
}
read_k 'as the settings page writes it' 'k="yes"\n' yes
read_k 'a bare yes' 'k=yes\n' yes
read_k 'a bare no' 'k=no\n' no
read_k 'a bare on' 'k=on\n' on
read_k 'a bare true' 'k=true\n' true
read_k 'a bare none' 'k=none\n' none
read_k 'a bare null' 'k=null\n' null
read_k 'a bare yes with spaces around it' 'k = yes \n' yes
read_k 'a bare yes on a CRLF line' 'k=yes\r\n' yes
read_k 'a key after a byte order mark' '\xef\xbb\xbfk="yes"\n' yes
read_k 'a bare Run once' 'k=run-once\n' run-once
read_k 'a ${...} in a path' 'k="/mnt/user/${HOME}/x"\n' '/mnt/user/${HOME}/x'
read_k 'two backslashes in a path' 'k="/mnt/user/a\\\\b"\n' '/mnt/user/a\\b'
read_k 'a backslash before a $' 'k="/mnt/user/a\\$b"\n' '/mnt/user/a\$b'
read_k 'single quotes' "k='a,b'\n" "'a,b'"
read_k 'a quote inside, not escaped' 'k="a"b"\n' 'a"b'
read_k 'an escaped quote, as the settings page posts a typed one' 'k="a\\"b"\n' 'a"b'
read_k 'a typed backslash before a typed quote' 'k="a\\\\"b"\n' 'a\"b'
read_k 'a typed backslash at the end' 'k="a\\"\n' "a\\"
read_k 'an HTML tag' 'k="/mnt/user/<b>x"\n' '/mnt/user/<b>x'
read_k 'an HTML entity' 'k="/mnt/user/a&amp;b"\n' '/mnt/user/a&amp;b'
read_k 'a note after the closing quote' 'k="yes" ; mine\n' 'yes" ; mine'
read_k 'no closing quote' 'k="yes\n' yes
read_k 'only spaces inside the quotes' 'k="  "\n' ''
read_k 'spaces inside the quotes around a value' 'k=" a "\n' ' a '
read_k 'an = at the end inside the quotes' 'k="a="\n' 'a='
read_k 'an = at the end of a bare value' 'k=a=\n' 'a='
read_k 'an = after the closing quote' 'k="x"=\n' 'x"='
read_k 'only an = as the value' 'k==\n' '='
read_k 'an = in the middle and at the end' 'k=a=b=\n' 'a=b='
read_k 'a section line above it' '[x\nk="yes"\n' yes
read_k 'a key with braces above it' 'a{b="1"\nk="yes"\n' yes
read_k 'a line PHP cannot parse above it' 'x=a"b\nk="yes"\n' yes
read_k 'the last of two lines' 'k="no"\nk="yes"\n' yes
read_k 'a later line with no =' 'k="yes"\nk\n' ''
read_k 'a last line without its newline' 'k="yes"' yes
read_k 'a schedule' 'k="0 0 * * *"\n' '0 0 * * *'
read_k 'an empty value' 'k=""\n' ''
read_k 'not set' 'other="1"\n' ''
read_k 'NUL bytes in the key, which a crash during a write can leave' 'k\0\0="yes"\n' yes
rm -f "$T/c.cfg"
result 'no config file: age_mover' "$(cfg_read "$T/c.cfg" k)" ''
result 'no config file: page' "$(php -r "$GET" "$PLUGIN/cfg.php" "$T/c.cfg" 2>&1)" ''
# mt_cfg, the pages' settings: the saved file over default.cfg
MERGE='require $argv[1]; echo json_encode(mt_cfg($argv[2], $argv[3]));'
printf 'a="1"\nb="2"\n' >"$T/default.cfg"
printf 'b="3"\nc=yes\n' >"$T/saved.cfg"
result 'the saved settings over the defaults' "$(php -r "$MERGE" "$PLUGIN/cfg.php" "$T/default.cfg" "$T/saved.cfg" 2>&1)" \
    '{"a":"1","b":"3","c":"yes"}'
result 'no saved settings: the defaults' "$(php -r "$MERGE" "$PLUGIN/cfg.php" "$T/default.cfg" "$T/c.cfg" 2>&1)" \
    '{"a":"1","b":"2"}'
# root reads a file whatever its mode, so these checks need a user without that
if [ "$(id -u)" != 0 ]; then
    printf 'k="yes"\n' >"$T/c.cfg" && chmod 000 "$T/c.cfg"
    result 'a file that cannot be read: age_mover' "$(cfg_read "$T/c.cfg" k)" ''
    result 'a file that cannot be read: age_mover finds it unreadable' "$(cfg_state "$T/c.cfg")" unreadable
    result 'a file that cannot be read: the page finds it unreadable' "$(php -r "$STATE" "$PLUGIN/cfg.php" "$T/c.cfg" 2>&1)" unreadable
    result 'a file that cannot be read: page' "$(php -r "$GET" "$PLUGIN/cfg.php" "$T/c.cfg" 2>&1)" '(cannot be read)'
    result 'saved settings that cannot be read: the defaults' \
        "$(php -r "$MERGE" "$PLUGIN/cfg.php" "$T/default.cfg" "$T/c.cfg" 2>&1)" '{"a":"1","b":"2"}'
fi
# a failing flash drive: the open works and the read fails (EIO), for root too; reading a folder fails the same way
mkdir "$T/folder.cfg"
ln -s /proc/self/mem "$T/eio.cfg"
for f in eio folder; do
    if [ "$f" = eio ] && [ ! -e /proc/self/mem ]; then
        echo "# skipped: a read that fails with EIO needs Linux's /proc/self/mem"
        continue
    fi
    result "a read that fails ($f): age_mover" "$(cfg_read "$T/$f.cfg" k 2>&1)" ''
    result "a read that fails ($f): age_mover finds it unreadable" "$(cfg_state "$T/$f.cfg")" unreadable
    result "a read that fails ($f): the page finds it unreadable" "$(php -r "$STATE" "$PLUGIN/cfg.php" "$T/$f.cfg" 2>&1)" unreadable
    result "a read that fails ($f): page" "$(php -r "$GET" "$PLUGIN/cfg.php" "$T/$f.cfg" 2>&1)" '(cannot be read)'
    result "a read that fails ($f): page, under Unraid's page handler" "$(php -r "$PAGE" "$PLUGIN/cfg.php" "$T/$f.cfg" 2>&1)" \
        '(cannot be read)'
done
# state <case> <file text, printf %b; - for no file> <want>: what age_mover (cfg_state) and the pages (mt_cfg_state) make of it
state() {
    rm -f "$T/s.cfg"
    [ "$2" = - ] || printf '%b' "$2" >"$T/s.cfg"
    state_is "$1" "$3"
}
state_is() {
    result "$1: age_mover" "$(cfg_state "$T/s.cfg" 2>&1)" "$2"
    result "$1: page" "$(php -r "$STATE" "$PLUGIN/cfg.php" "$T/s.cfg" 2>&1)" "$2"
}
state 'settings' 'k="yes"\n' ''
state 'no file' - missing
state 'an empty file' '' empty
head -c 4096 /dev/zero >"$T/s.cfg"
state_is 'only NUL bytes, as a crash during a write can leave' empty
state 'only blank lines and spaces' ' \n\t\n\r\n\v\f\n' empty
state 'only a byte order mark' '\xef\xbb\xbf' empty
state 'only a comment' '# k="yes"\n' empty
state 'only a section line' '[k]\n' empty
state 'only a value with no key' '="yes"\n' empty
state 'only a key with a space inside' 'a k="yes"\n' empty
state 'only a key with braces' 'a{k}="yes"\n' empty
state 'only bytes that are not text' '\xff\xfe\x01\n' empty
state 'a setting after a line of NUL bytes' '\0\0\0\nk="yes"\n' ''
state 'a setting after NUL bytes on its line' '\0\0k="yes"\n' ''
state 'a NUL inside a comment, which the readers drop: still a comment' '# x\0k="yes"\n' empty
state 'a setting with spaces around its key' ' \tk = "yes"\n' ''
state 'a setting after a byte order mark' '\xef\xbb\xbfk="yes"\n' ''
state 'a setting on a CRLF line' 'k="yes"\r\n' ''
state 'a key with no =, which reads as blank' 'k\n' ''
state 'a key with no = on a CRLF line' 'k \r\n' ''
state 'a key of digits' '1="yes"\n' ''
state 'a blank setting' 'k=""\n' ''
# why_is <state> <want>: what an Error says of a file in that state, in age_mover (cfg_why) and in PHP (MT_CFG_WHY)
why_is() {
    result "an Error on a file in state [$1]: age_mover" "$(cfg_why "$1")" "$2"
    result "an Error on a file in state [$1]: PHP" "$(php -r 'require $argv[1]; echo MT_CFG_WHY[$argv[2]] ?? "";' "$PLUGIN/cfg.php" "$1" 2>&1)" "$2"
}
why_is missing 'does not exist'
why_is unreadable 'cannot be read'
why_is empty 'holds no settings'
why_is '' ''
# the other ini reads are of Unraid's own files; a call has its argument next, or on the next line, so a comment is not counted
READS=$(grep -nE '(parse_plugin_cfg|parse_ini_(file|string)|my_parse_ini_(file|string))\([[:space:]]*([@$"'"'"']|$)' \
    "$PLUGIN"/*.php "$PLUGIN"/*.page plugins/ca.mover.tuning.plg)
OTHERS=$(printf '%s\n' "$READS" | grep -vE '(var\.ini|unraid-version|mover\.ini|dynamix\.cfg|\$stateFile)')
result 'every other ini read is of an Unraid file' "$OTHERS" ''
result 'the other ini reads were found' "$([ -n "$READS" ] && echo found)" found
echo "# test_cfg_read.sh: $((CHECKS - FAILS)) of $CHECKS checks passed"
[ "$FAILS" = 0 ]
