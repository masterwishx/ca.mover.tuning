<?PHP
// No #! line: php-fpm prints it into a page that includes this file. The plugin's one PHP reader of its config files:
// each line is read as cfg.sh's cfg_read reads it, so a page shows the value age_mover acts on.

const MT_DEFAULT_CFG = '/usr/local/emhttp/plugins/ca.mover.tuning/default.cfg';
const MT_SAVED_CFG = '/boot/config/plugins/ca.mover.tuning/ca.mover.tuning.cfg';
// cfg.sh's CFG_LOCK_FILE
const MT_CFG_LOCK = '/var/run/ca.mover.tuning.cfg.lock';
// a setting's name; cfg.sh's cfg_state matches the same
const MT_CFG_NAME = '/\A[A-Za-z0-9_]+\z/';
// what an Error says of a file in each mt_cfg_state
const MT_CFG_WHY = ['missing' => 'does not exist', 'unreadable' => 'cannot be read', 'empty' => 'holds no settings'];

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
        // NULs go, as bash's read drops them in cfg_read
        $pair = explode('=', str_replace("\0", '', $line), 2);
        $value = trim($pair[1] ?? '', $space);
        $value = substr($value, -1) === '"' ? substr($value, 0, -1) : $value;
        $value = substr($value, 0, 1) === '"' ? substr($value, 1) : $value;
        $value = str_replace('\\"', '"', $value);
        $cfg[trim(preg_replace('/^\xEF\xBB\xBF/', '', $pair[0]), $space)] = trim($value, $space) === '' ? '' : $value;
    }
    return $cfg;
}

/** $file's state by $read, mt_cfg_file's read of it: missing, unreadable, empty (no setting) or '', as cfg.sh's cfg_state */
function mt_cfg_state($read, $file)
{
    if ($read === false) {
        return 'unreadable';
    }
    if (preg_grep(MT_CFG_NAME, array_keys($read)) !== []) {
        return '';
    }
    return file_exists($file) === true ? 'empty' : 'missing';
}

/** cfg.sh's config lock, taken: the handle, held until closed or the request ends; false and $error when it is not */
function mt_cfg_lock(&$error = null)
{
    $path = getenv('MT_CFG_LOCK');
    $path = is_string($path) === true && $path !== '' ? $path : MT_CFG_LOCK;
    // 'e': a #command update.php starts does not keep it
    $lock = @fopen($path, 'ce');
    if ($lock === false) {
        $error = "the config lock $path cannot be opened";
        return false;
    }
    for ($try = 0; $try < 100; $try++) {
        if (flock($lock, LOCK_EX | LOCK_NB) === true) {
            return $lock;
        }
        usleep(100000);
    }
    fclose($lock);
    $error = "the config lock $path could not be taken within 10 seconds";
    return false;
}

/** Unraid's notification of MT_LOG_MESSAGE, with age_mover's unraid_notify subject, level and link; $docroot: Unraid's */
function mt_notify($docroot = '/usr/local/emhttp')
{
    putenv("MT_NOTIFY=$docroot/webGui/scripts/notify");
    exec('"$MT_NOTIFY" -s "Mover Tuning Notification" -d "$MT_LOG_MESSAGE" -i warning -l "/Settings/Scheduler"');
}

/** The saved settings over default.cfg's, as Unraid's parse_plugin_cfg merges them; $saved gets mt_cfg_file's read */
function mt_cfg($defaultFile = MT_DEFAULT_CFG, $savedFile = MT_SAVED_CFG, &$saved = null)
{
    $default = mt_cfg_file($defaultFile);
    $saved = mt_cfg_file($savedFile);
    return array_replace(is_array($default) === true ? $default : [], is_array($saved) === true ? $saved : []);
}
