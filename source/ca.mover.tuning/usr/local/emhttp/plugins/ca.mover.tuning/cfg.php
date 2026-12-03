<?PHP
// No #! line: php-fpm prints it into a page that includes this file. The plugin's one PHP reader of its config files:
// each line is read as cfg.sh's cfg_read reads it, so a page shows the value age_mover acts on.

/** One config file's settings, each as cfg_read gives it: [] when the file is not there, false when it cannot be read */
function mt_cfg_file($file)
{
    if (file_exists($file) === false) {
        return [];
    }
    $lines = @file($file, FILE_IGNORE_NEW_LINES);
    if ($lines === false) {
        return false;
    }
    $space = " \t\n\r\x0B\x0C";
    $cfg = [];
    foreach ($lines as $line) {
        $pair = explode('=', $line, 2);
        $value = trim($pair[1] ?? '', $space);
        $value = substr($value, -1) === '"' ? substr($value, 0, -1) : $value;
        $value = substr($value, 0, 1) === '"' ? substr($value, 1) : $value;
        $value = str_replace('\\"', '"', $value);
        $cfg[trim(preg_replace('/^\xEF\xBB\xBF/', '', $pair[0]), $space)] = trim($value, $space) === '' ? '' : $value;
    }
    return $cfg;
}

/** The plugin's settings: the saved ones over default.cfg's, as Unraid's parse_plugin_cfg merges them */
function mt_cfg($defaultFile = '/usr/local/emhttp/plugins/ca.mover.tuning/default.cfg', $savedFile = '/boot/config/plugins/ca.mover.tuning/ca.mover.tuning.cfg')
{
    $default = mt_cfg_file($defaultFile);
    $saved = mt_cfg_file($savedFile);
    return array_replace(is_array($default) === true ? $default : [], is_array($saved) === true ? $saved : []);
}
