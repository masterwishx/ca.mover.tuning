<?PHP
// No #! line: php-fpm prints it into a page that includes this file. The plugin's one PHP reader of its config files:
// each line is read as cfg.sh's cfg_read reads it, so a page shows the value age_mover acts on.

const MT_DEFAULT_CFG = '/usr/local/emhttp/plugins/ca.mover.tuning/default.cfg';
const MT_SAVED_CFG = '/boot/config/plugins/ca.mover.tuning/ca.mover.tuning.cfg';

/** One config file's settings, each as cfg_read gives it: [] when the file is not there, false when it cannot be read */
function mt_cfg_file($file)
{
    if (file_exists($file) === false) {
        return [];
    }
    // a read that fails after the open (EIO on a failing flash) gives [] and a notice, not false; a handler of its own
    // sees the notice, which error_get_last() misses under a page's handler (Unraid's evalContent.php)
    $failed = false;
    set_error_handler(function () use (&$failed) {
        $failed = true;
        return true;
    });
    $lines = file($file, FILE_IGNORE_NEW_LINES);
    restore_error_handler();
    if ($lines === false || $failed === true) {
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

/** Whether $read, mt_cfg_file's read of $file, found no file: the plg's install writes a missing saved one, Defaults too */
function mt_cfg_missing($read, $file)
{
    return $read === [] && file_exists($file) === false;
}

/** The saved settings over default.cfg's, as Unraid's parse_plugin_cfg merges them; $saved gets mt_cfg_file's read */
function mt_cfg($defaultFile = MT_DEFAULT_CFG, $savedFile = MT_SAVED_CFG, &$saved = null)
{
    $default = mt_cfg_file($defaultFile);
    $saved = mt_cfg_file($savedFile);
    return array_replace(is_array($default) === true ? $default : [], is_array($saved) === true ? $saved : []);
}
