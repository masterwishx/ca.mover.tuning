<?PHP
// The Pause, Resume and Stop buttons of MoverTuningProgress.page; age_mover pauses only a run that is moving files and
// soft stops only a Mover Tuning run
$action = $_POST['action'] ?? '';
if ($action === 'pause') {
    exec('/usr/local/emhttp/plugins/ca.mover.tuning/age_mover pause'); // nosemgrep
} elseif ($action === 'resume') {
    exec('/usr/local/emhttp/plugins/ca.mover.tuning/age_mover resume'); // nosemgrep
} elseif ($action === 'softstop') {
    exec('/usr/local/emhttp/plugins/ca.mover.tuning/age_mover softstop'); // nosemgrep
}
?>
