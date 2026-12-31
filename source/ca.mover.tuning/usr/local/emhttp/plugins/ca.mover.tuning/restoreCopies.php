<?PHP
// No #!/usr/bin/php line here: php-fpm would send it as body text before this runs, and the status could not be set
// POST only: Unraid checks the CSRF token of POSTs alone, so a plain link could otherwise start it
if (($_SERVER['REQUEST_METHOD'] ?? '') !== 'POST') {
	http_response_code(405);
	header('Allow: POST');
	exit;
}
require_once __DIR__ . '/perShareMover.php';
if (mt_move_running() === true) {
	http_response_code(409);
	exit;
}
// detached, as mover.php's runMover: it can outlive the request. Its notice and its log say how it ended
putenv("MOVER_RUN_METHOD=web button");
exec("/usr/local/emhttp/plugins/ca.mover.tuning/age_mover restorecopies >/dev/null 2>&1 &");
// the page asks for this word: Unraid can answer a POST it refuses, as with an old CSRF token, with an empty 200
echo 'started';
?>
