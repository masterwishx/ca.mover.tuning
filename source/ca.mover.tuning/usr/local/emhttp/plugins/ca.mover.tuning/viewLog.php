<?PHP
// One file from the log folder for the Log files row on the Mover Tuning tab: shown in the browser, or saved with download=1.
// Only a name from the list of logs is served, so no other file can be asked for.
require_once '/usr/local/emhttp/plugins/ca.mover.tuning/logFiles.php';
require_once '/usr/local/emhttp/plugins/ca.mover.tuning/cfg.php';
$name = is_string($_GET['file'] ?? null) === true ? $_GET['file'] : '';
$file = moverLogFiles(mt_cfg())[$name] ?? '';
// $file comes from moverLogFiles, never from the request; open it first, as a run's log cleanup can delete it at any time
$log = $file === '' ? false : @fopen($file, 'rb'); // nosemgrep
header('Content-Type: text/plain; charset=utf-8');
header('X-Content-Type-Options: nosniff');
// a notice's View link outlives the log it names
if ($log === false) {
    http_response_code(404);
    echo "This log is not among Mover Tuning's logs: it deletes them after the days set in Delete Mover Log files over than this days old, and those in /tmp go at a reboot. The Log files row on its tab (Settings > Scheduler) lists the logs it has.\n";
    exit;
}
header('Content-Disposition: ' . (($_GET['download'] ?? '') === '1' ? 'attachment' : 'inline') . "; filename=\"$name\"");
fpassthru($log);
fclose($log);
?>
