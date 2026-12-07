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
    // and a notification: the page reloaded after Apply does not show a lock failure. $docroot: update.php's
    mt_notify($docroot);
} else {
    // the file's own settings, which the #loaded rule below keeps
    $mtFile = $mtSaved;
    // the settings page shows default.cfg's settings when the saved file holds none, so Apply saves those under the posted
    if ($file === MT_SAVED_CFG && in_array(mt_cfg_state($mtSaved, $file), ['missing', 'empty'], true) === true) {
        $mtSaved = mt_cfg_file(MT_DEFAULT_CFG);
        $mtSaved = is_array($mtSaved) === true ? $mtSaved : [];
    }
    $keys = [];
    foreach ($mtSaved as $mtKey => $mtValue) {
        // not a blank, # or [section line: update.php would write it back as a key="" line
        if (preg_match(MT_CFG_NAME, (string)$mtKey) === 1) {
            $keys[$mtKey] = str_replace('"', '\"', $mtValue);
        }
    }
    // #loaded[KEY]: the value the page showed. Posted unchanged, a KEY the file has keeps the file's value, which a run may
    // have changed since the page loaded (a Run once reset)
    $mtShown = $_POST['#loaded'] ?? [];
    foreach (is_array($mtShown) === true ? $mtShown : [] as $mtKey => $mtValue) {
        if (preg_match(MT_CFG_NAME, (string)$mtKey) === 1 && array_key_exists($mtKey, $mtFile) === true
            && ($_POST[$mtKey] ?? null) === $mtValue) {
            unset($_POST[$mtKey]);
        }
    }
}
