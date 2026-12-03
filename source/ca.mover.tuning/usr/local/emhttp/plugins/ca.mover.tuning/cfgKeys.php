<?PHP
// No #! line: php-fpm would print it. update.php includes this (#include, settings forms) after it reads $file into $keys with
// PHP's ini parser and before it writes $keys: they are read as age_mover reads them instead, each " stored as \" as posted.
require_once __DIR__ . '/cfg.php';

// held until update.php's request ends, so past its write: a cfg_set from a run waits for it (cfg.sh)
$mtCfgLock = mt_cfg_lock($mtLockError);
$mtSaved = $mtCfgLock === false ? false : mt_cfg_file($file);
if ($mtSaved === false) {
    // update.php would write only the posted keys and drop the rest, or write over a run's change
    $save = false;
    $mtWhy = $mtCfgLock === false ? $mtLockError : "$file cannot be read";
    putenv("MT_LOG_MESSAGE=Error: $mtWhy, so the settings were not saved.");
    exec('logger -t move "$MT_LOG_MESSAGE"');
    // and mover.php's notification: the page reloaded after Apply does not show a lock failure
    putenv("MT_NOTIFY=$docroot/webGui/scripts/notify");
    exec('"$MT_NOTIFY" -s "Mover Tuning Notification" -d "$MT_LOG_MESSAGE" -i warning -l "/Settings/Scheduler"');
} else {
    // a setting's name: not a blank, # or [section line
    $mtName = '/\A[A-Za-z0-9_]+\z/';
    $keys = [];
    foreach ($mtSaved as $mtKey => $mtValue) {
        // update.php would write any other key back as a key="" line
        if (preg_match($mtName, (string)$mtKey) === 1) {
            $keys[$mtKey] = str_replace('"', '\"', $mtValue);
        }
    }
    // #loaded[KEY]: the value the page showed. Posted unchanged, a KEY the file has keeps the file's value, which a run may
    // have changed since the page loaded (a Run once reset)
    $mtShown = $_POST['#loaded'] ?? [];
    foreach (is_array($mtShown) === true ? $mtShown : [] as $mtKey => $mtValue) {
        if (preg_match($mtName, (string)$mtKey) === 1 && array_key_exists($mtKey, $keys) === true
            && ($_POST[$mtKey] ?? null) === $mtValue) {
            unset($_POST[$mtKey]);
        }
    }
}
