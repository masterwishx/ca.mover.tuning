#!/bin/bash
# shellcheck disable=SC1091,SC2016 # cfg.sh is the plugin's own; the $ in PHP code and in the cases' config text is literal
# Apply on the settings pages: Unraid's update.php save (7.4.1, copied below) with the shipped cfgKeys.php as its #include,
# checked by the file it writes. Needs php.
cd "$(dirname "$0")/../.." || exit 2
DOCROOT=$(pwd -P)/source/ca.mover.tuning/usr/local/emhttp
PLUGIN=$DOCROOT/plugins/ca.mover.tuning
command -v php >/dev/null || { echo "test_apply_keys.sh: php is missing" >&2; exit 2; }
. "$PLUGIN/cfg.sh" || exit 2
T=$(mktemp -d) || exit 2
trap 'rm -rf "$T"' EXIT
CHECKS=0 FAILS=0
result() {
    CHECKS=$((CHECKS + 1))
    if [ "$2" = "$3" ]; then
        echo "ok - $1"
    else
        FAILS=$((FAILS + 1))
        echo "not ok - $1: got [$2], wanted [$3]"
    fi
}
# the system's logger: records the plugin's syslog lines
mkdir "$T/bin" || exit 2
printf '#!/bin/sh\nprintf "%%s\\n" "$*" >>"%s/syslog"\n' "$T" >"$T/bin/logger" && chmod +x "$T/bin/logger" || exit 2
cat >"$T/update.php" <<'EOF'
<?php
// Unraid 7.4.1 /usr/local/emhttp/update.php:59-106 verbatim, after Wrappers.php:25-40 (file_put_contents_atomic);
// $docroot and $_POST as the web server and a settings form give them: #file, #include, #apply, then KEY VALUE pairs
$docroot = $argv[1];
$_POST = ['#file' => $argv[2], '#include' => 'plugins/ca.mover.tuning/cfgKeys.php', '#apply' => 'Apply'];
for ($i = 3; $i + 1 < $argc; $i += 2) {
  $_POST[$argv[$i]] = $argv[$i + 1];
}
function my_logger($message) {
  fwrite(STDERR, "my_logger: $message\n");
}
function file_put_contents_atomic($filename,$data) {
  while (true) {
    $suffix = rand();
    if (!is_file("$filename$suffix")) break;
  }
  $renResult = false;
  $writeResult = @file_put_contents("$filename$suffix",$data) === strlen($data);
  if ($writeResult)
    $renResult = @rename("$filename$suffix",$filename);
  if (!$writeResult || !$renResult) {
    my_logger("File_put_contents_atomic failed to write / rename $filename");
    @unlink("$filename$suffix");
    return false;
  }
  return strlen($data);
}
if (isset($_POST['#file'])) {
  $file = $_POST['#file'];
  $raw_file = isset($_POST['#raw_file']) ? ($_POST['#raw_file'] === 'true') : false;
  // prepend with boot (boot device) if path is relative
  if ($file && $file[0]!='/') $file = "/boot/config/plugins/$file";
  $section = $_POST['#section'] ?? false;
  $cleanup = isset($_POST['#cleanup']);

  $default = [];
  if($file && isset($_POST['#default'])) {
    if(isset($_POST['#defaultfile'])) {
      $defaultfile = $_POST['#defaultfile'];
      if ($defaultfile && $defaultfile[0]!='/') $defaultfile = "$docroot/plugins/$defaultfile";
      $default = parse_ini_file($defaultfile, $section) ?: [];
    } elseif(isset($_POST['#defaults'])) {
      $default = is_array($_POST['#defaults']) ? ($_POST['#defaults'] ?: []) : [];
    } else {
      $default = parse_ini_file("$docroot/plugins/".basename(dirname($file))."/default.cfg", $section) ?: [];
    }
  }

  // if the file is not a raw file, it can be parsed
  $keys = (is_file($file) && !$raw_file) ? (parse_ini_file($file, $section) ?: []) : [];

  // the 'save' switch can be reset by the include file to disallow settings saving
  $save = true;
  if (isset($_POST['#include'])) {
    $include = realpath($docroot.'/'.$_POST['#include']);
    if (strpos($include, $docroot) === 0) include $include; else {
      syslog(LOG_INFO, "Include file not allowed: $include. Settings not saved!");
      $save = false;
    }
  }
  if ($save) {
    $text = "";
    if ($section) {
      foreach ($_POST as $key => $value) if ($key[0]!='#') $keys[$section][$key] = $default[$section][$key] ?? $value;
      foreach ($keys as $section => $block) {
        $text .= "[$section]\n";
        foreach ($block as $key => $value) if (strlen($value) || !$cleanup) $text .= "$key=\"$value\"\n";
      }
    } else {
      foreach ($_POST as $key => $value) if ($key[0]!='#') $keys[$key] = $default[$key] ?? $value;
      foreach ($keys as $key => $value) if (strlen($value) || !$cleanup) $text .= "$key=\"$value\"\n";
    }
    @mkdir(dirname($file));
    file_put_contents_atomic($file,$text);
  }
}
EOF
# apply [KEY VALUE]...: one Apply of a settings form on $T/c.cfg, posting those keys
apply() {
    PATH="$T/bin:$PATH" php -d display_errors=stderr "$T/update.php" "$DOCROOT" "$T/c.cfg" "$@" 2>>"$T/stderr"
}
# page_value KEY: what the settings page shows for KEY after the Apply
page_value() {
    php -r 'require $argv[1]; echo mt_cfg_file($argv[2])[$argv[3]] ?? "(unset)";' "$PLUGIN/cfg.php" "$T/c.cfg" "$1"
}
# Unraid's escapeQuotes (HeadInlineJS.php:309) and the plugin's mtEscapeQuotes: what the form posts for a typed text value
posted() {
    printf '%s' "${1//\"/\\\"}"
}

printf 'a=yes\nb="x"\nc="a\\"b"\n' >"$T/c.cfg"
apply b y
result 'a key the form does not post keeps the value age_mover reads' "$(cat "$T/c.cfg")" "$(printf 'a="yes"\nb="y"\nc="a\\"b"')"

printf 'a="1"\nk="a"b"\n[x\n#note\n\nb="2"\n' >"$T/c.cfg"
apply b 3
result "a file PHP's ini parser refuses keeps every setting, and only the settings" "$(cat "$T/c.cfg")" \
    "$(printf 'a="1"\nk="a\\"b"\nb="3"')"
printf 'a="1"\nx-y="2"\n' >"$T/c.cfg"
apply a 4
result "a line PHP's ini parser reads but no setting has that name is dropped" "$(cat "$T/c.cfg")" 'a="4"'

# a hand edit age_mover reads oddly: the Apply keeps age_mover's reading of it, as it does for every key not posted
printf 'a="1"\nv="yes" ; note\nk="yes"\nk\n' >"$T/c.cfg"
apply a 5
result 'a note after the closing quote: age_mover reads the same after the Apply' "$(cfg_read "$T/c.cfg" v)" 'yes" ; note'
result 'a later line with no =: age_mover still reads it as unset' "$(cfg_read "$T/c.cfg" k)" ''
result 'hand edits age_mover reads oddly: the file written' "$(cat "$T/c.cfg")" "$(printf 'a="5"\nv="yes\\" ; note"\nk=""')"

printf 's="x"\n' >"$T/c.cfg"
apply s "$(posted 'a"b')"
result 'a quote typed on the page: the page shows it' "$(page_value s)" 'a"b'
apply s "$(posted "$(page_value s)")"
result 'a quote typed on the page: one Apply later, still one quote' "$(cat "$T/c.cfg")" 's="a\"b"'
result 'a quote typed on the page: age_mover reads what was typed' "$(cfg_read "$T/c.cfg" s)" 'a"b'
cp "$T/c.cfg" "$T/applied.cfg"
printf 's="x"\n' >"$T/c.cfg"
cfg_set "$T/c.cfg" s 'a"b'
result 'cfg_set stores a quote as an Apply does' "$(cat "$T/c.cfg")" "$(cat "$T/applied.cfg")"

rm -f "$T/c.cfg"
apply a 1
result 'no settings file yet: the posted settings' "$(cat "$T/c.cfg")" 'a="1"'

# root reads a file whatever its mode, so this check needs a user without that
if [ "$(id -u)" != 0 ]; then
    printf 'a="1"\nb="2"\n' >"$T/c.cfg" && chmod 000 "$T/c.cfg"
    apply a 9
    chmod 644 "$T/c.cfg"
    result 'a settings file that cannot be read is not rewritten' "$(cat "$T/c.cfg")" "$(printf 'a="1"\nb="2"')"
    result 'a settings file that cannot be read: the syslog line' "$(cat "$T/syslog" 2>/dev/null)" \
        "-t move Error: $T/c.cfg cannot be read, so the settings were not saved."
fi
result 'cfgKeys.php and cfg.php raised no PHP warning' "$(grep -E 'cfg(Keys)?\.php' "$T/stderr")" ''
result 'cfgKeys.php starts at <? (php-fpm prints anything before it)' "$(head -c 2 "$PLUGIN/cfgKeys.php")" '<?'
FORMS=$(grep -c 'action="/update.php"' "$PLUGIN"/*.page | awk -F: '{n += $2} END {print n}')
INCLUDES=$(grep -c 'name="#include" value="plugins/ca.mover.tuning/cfgKeys.php"' "$PLUGIN"/*.page | awk -F: '{n += $2} END {print n}')
result 'every settings form posts cfgKeys.php as its #include' "$INCLUDES of $FORMS" "$FORMS of $FORMS"
result 'the settings forms were found' "$([ "$FORMS" -gt 0 ] && echo found)" found
echo "# test_apply_keys.sh: $((CHECKS - FAILS)) of $CHECKS checks passed"
[ "$FAILS" = 0 ]
