#!/bin/bash
# update.sh DOCROOT FILE [NAME VALUE]...: one Apply through the copy of Unraid's update.php below; a heredoc, not a .php file,
# so Codacy does not lint Unraid's code as the plugin's
exec php -d display_errors=stderr -- "$@" <<'EOF'
<?php
// Unraid 7.4.1 update.php:59-106 verbatim, after Wrappers.php:25-40 (file_put_contents_atomic). $docroot, then $_POST as a
// settings form posts it: #file, #include, #apply, then NAME VALUE pairs, parsed as PHP parses a form's (#loaded[KEY])
$docroot = $argv[1];
$posted = [];
for ($i = 3; $i + 1 < $argc; $i += 2) {
  $posted[] = urlencode($argv[$i]) . '=' . urlencode($argv[$i + 1]);
}
parse_str(implode('&', $posted), $_POST);
$_POST = ['#file' => $argv[2], '#include' => 'plugins/ca.mover.tuning/cfgKeys.php', '#apply' => 'Apply'] + $_POST;
function my_logger($message) {
  fwrite(STDERR, "my_logger: $message\n");
}
function file_put_contents_atomic($filename,$data) {
  // UPDATE_PAUSE=<folder>: not Unraid's; once the include has read the file, wait there for go, as on a slow flash
  $pause = getenv('UPDATE_PAUSE');
  if ($pause !== false) {
    touch("$pause/ready");
    for ($i = 0; $i < 300 && !file_exists("$pause/go"); $i++) usleep(100000);
  }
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
