<?PHP
// The names for the Log files row on the Mover Tuning tab, newest first: the files viewLog.php serves.
require_once '/usr/local/emhttp/plugins/ca.mover.tuning/logFiles.php';
require_once '/usr/local/emhttp/plugins/ca.mover.tuning/cfg.php';
header('Content-Type: application/json');
echo json_encode(array_keys(moverLogFiles(mt_cfg())));
?>
