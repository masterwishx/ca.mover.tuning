<?PHP
// No #! line: php-fpm would print it. update.php includes this (#include, settings forms) after it reads $file into $keys with
// PHP's ini parser and before it writes $keys: they are read as age_mover reads them instead, each " stored as \" as posted.
require_once __DIR__ . '/cfg.php';

$mtSaved = mt_cfg_file($file);
if ($mtSaved === false) {
    // update.php would write only the posted keys and drop the rest
    $save = false;
    putenv("MT_LOG_MESSAGE=Error: $file cannot be read, so the settings were not saved.");
    exec('logger -t move "$MT_LOG_MESSAGE"');
} else {
    $keys = [];
    foreach ($mtSaved as $mtKey => $mtValue) {
        // a key that is not a name (a blank, # or [section line) is no setting: update.php would write it back as a key="" line
        if (preg_match('/\A[A-Za-z0-9_]+\z/', (string)$mtKey) === 1) {
            $keys[$mtKey] = str_replace('"', '\"', $mtValue);
        }
    }
}
