#!/usr/bin/php
<?PHP
require_once("/usr/local/emhttp/plugins/dynamix/include/Wrappers.php");
require_once("/usr/local/emhttp/plugins/ca.mover.tuning/cfg.php");
require_once("/usr/local/emhttp/plugins/ca.mover.tuning/perShareMover.php");

$cfg = mt_cfg(MT_DEFAULT_CFG, MT_SAVED_CFG, $savedCfg);
$vars = @parse_ini_file("/var/local/emhttp/var.ini");
// a web request (Move button, status check) may have no $argv[1]
$mode = $argv[1] ?? "";
$cron = $mode === "crond";
$watchdog = $mode === "watchdog";
$bash = $mode === "bash";
$args = [];
// the forced-move schedule (updateCron.php make_cron) calls: mover.php force start
$force = $mode === "force";
// the per-share Move (moveShareNow.php) calls: mover.php share, with the share name in MOVER_SHARE
$share = $mode === "share";

// Read-only status check (no state change, no CSRF risk)
if (empty($_GET['check']) === false) {
    echo mt_move_running() === true ? "1" : "0";
    exit;
}

/**
 * Write a message to syslog under the "move" tag, when plugin logging is enabled.
 *
 * @param string $string Message to log.
 * @return void
 */
function logger($string)
{
    global $cfg;

    if ($cfg['logging'] === 'yes') {
        // the message goes through the environment so the command stays literal for the code scanner
        putenv("MT_LOG_MESSAGE=$string");
        exec('logger -t move "$MT_LOG_MESSAGE"');
    }
}

/**
 * End a start whose saved settings are missing, cannot be read or hold none, as default.cfg's stand in for them in $cfg:
 * the Error goes to syslog and a notification whatever the settings, and to the terminal of a CLI start.
 *
 * @return void
 */
function refuseWithoutSettings()
{
    global $savedCfg, $bash;

    $why = MT_CFG_WHY[mt_cfg_state($savedCfg, MT_SAVED_CFG)] ?? '';
    if ($why === '') {
        return;
    }
    putenv("MT_LOG_MESSAGE=Error: " . MT_SAVED_CFG . " $why, so no move was started.");
    exec('logger -t move "$MT_LOG_MESSAGE"');
    // the notify setting cannot be read either
    mt_notify();
    if ($bash === true) {
        echo getenv("MT_LOG_MESSAGE") . "\n";
    }
    exit(1);
}

/**
 * Launch a mover command, detaching it when the caller is a web request.
 *
 * A mover run can last hours. Under the web UI the request stream is the
 * process's stdout, so a disconnect SIGPIPEs the mover and any before/after
 * script. CLI and cron keep the blocking behaviour because their stdout is
 * already durable.
 *
 * @param string $cmd Full shell command line used to launch the mover.
 * @return void
 */
function runMover($cmd)
{
    if (PHP_SAPI === 'cli') {
        passthru($cmd); // nosemgrep
        return;
    }

    logger("Detached from web request; mover output continues in syslog and the mover log");
    // stdout is discarded rather than piped to logger: on this path age_mover's
    // mvlogger already writes each message to syslog, so piping would double it.
    // The run outlives the request and reparents to PID 1, so name the launcher.
    putenv("MOVER_RUN_METHOD=web button");
    exec($cmd . " >/dev/null 2>&1 &"); // nosemgrep

    // Wait for the run to claim the pid file, or with_scripts its hold, so the page's status poll does
    // not race a mover that has not started yet.
    for ($i = 0; $i < 50 && mt_move_running() === false; $i++) {
        usleep(100000);
    }
}

/**
 * Nice level and ionice class from the two priority dropdowns, or the defaults for any other value.
 *
 * @return array{0: string, 1: string} [niceLevel, ioLevel]
 */
function moverPriority()
{
    global $cfg;

    $allowedIO = ["-c 2 -n 0", "-c 2 -n 7", "-c 3"];
    $niceLevel = (string) (int) ($cfg['moverNice'] ?? 0);
    $ioLevel = in_array($cfg['moverIO'] ?? "", $allowedIO, true) === true ? $cfg['moverIO'] : "-c 2 -n 0";
    return [$niceLevel, $ioLevel];
}

// Keep each command literal: a command built from a variable is flagged by the code scanner.
function setWriteMethod($method)
{
    if ($method === "1") {
        exec("/usr/local/sbin/mdcmd set md_write_method 1");
    } elseif ($method === "0") {
        exec("/usr/local/sbin/mdcmd set md_write_method 0");
    } elseif ($method === "auto") {
        exec("/usr/local/sbin/mdcmd set md_write_method auto");
    }
}

// with_scripts reads the before and after scripts from the environment, so the command line stays constant
function scriptEnv()
{
    global $cfg;

    putenv("MT_BEFORE_SCRIPT=" . ($cfg['beforeScript'] ?? ""));
    putenv("MT_AFTER_SCRIPT=" . ($cfg['afterScript'] ?? ""));
}

// A paused check, rebuild or clear keeps mdResyncPos but has mdResync 0, which Unraid's Pause/Resume button reads too
function resyncRunning()
{
    global $vars;

    return (int) ($vars['mdResync'] ?? 0) > 0;
}

/**
 * Resume a paused run when a scheduled run finds one, so a forgotten pause cannot leave the cache filling up.
 *
 * @return void
 */
function resumePaused()
{
    exec('/usr/local/emhttp/plugins/ca.mover.tuning/age_mover resume', $output); // nosemgrep
    if (in_array('mover: resumed', $output, true) === true) {
        logger("Mover Tuning was paused: the scheduled run resumed it");
    }
}

// The forced move runs Unraid's own mover on its own schedule, without the plugin's filters or the Mover Tuning
// schedule and parity settings. Its own parity option, the two priorities, turbo write and the scripts apply to it.
function forceMove()
{
    global $vars, $cfg;

    if ($cfg['forceParity'] !== "yes" && resyncRunning() === true) {
        logger("Parity Check / Rebuild in Progress.  Not running forced move");
        return;
    }
    if (mt_move_running() === true) {
        logger("Mover already running");
        resumePaused();
        return;
    }
    $mover = "/usr/local/sbin/mover";
    if (version_compare($vars['version'] ?? '0.0.0', '7.2.1', '<') === true) {
        $mover = "/usr/local/sbin/mover.old";
    }
    [$niceLevel, $ioLevel] = moverPriority();
    $writeMethod = $vars['md_write_method'] ?? "";
    $turbo = $cfg['enableTurbo'] === "yes" && in_array($writeMethod, ["0", "1", "auto"], true) === true;

    if ($turbo === true) {
        logger("Forcing turbo write on");
        setWriteMethod("1");
        // age_mover's force_turbo then leaves the write method to this function
        putenv("MT_TURBO_FORCED=yes");
    }
    logger("Starting forced move (Unraid mover)");
    scriptEnv();
    // cron runs this under the CLI, where runMover blocks until the move ends; the restore below relies on that
    runMover("ionice $ioLevel nice -n $niceLevel /usr/local/emhttp/plugins/ca.mover.tuning/with_scripts $mover start");
    if ($turbo === true) {
        logger("Restoring original turbo write mode");
        setWriteMethod($writeMethod);
    }
}

// The per-share Move runs share_mover with the two priorities and the scripts. Started by hand, it never waits for a
// parity check. The name comes from the environment and reaches the shell only as "$MOVER_SHARE", never parsed.
function moveShare()
{
    $shareName = getenv("MOVER_SHARE");
    $cfgs = glob("/boot/config/shares/*.cfg");
    $shares = $cfgs === false ? [] : array_map(fn($cfg) => basename($cfg, ".cfg"), $cfgs);
    if (is_string($shareName) === false || in_array($shareName, $shares, true) === false) {
        logger("Refusing the per-share move: no such share");
        return;
    }
    [$niceLevel, $ioLevel] = moverPriority();
    scriptEnv();
    logger("Starting the per-share move of $shareName");
    runMover("ionice $ioLevel nice -n $niceLevel /usr/local/emhttp/plugins/ca.mover.tuning/with_scripts /usr/local/emhttp/plugins/ca.mover.tuning/share_mover \"\$MOVER_SHARE\"");
}

//function startMover($options = "start")
function startMover()
{
    global $vars, $cfg, $cron, $watchdog, $bash, $argv, $args;

    if (empty($argv[2]) === false) {
        $args[] = trim($argv[2]);
    }

    if ($cfg['debuglogging'] === 'yes') {
        // If run manually by bash cli
        if ($bash === true) {
            logger("Manually executed (bash)\n");
        }
        // If run via crond then log it as cron
        else if ($cron === true) {
            logger("Auto executed (crond)\n");
        }
        else if ($watchdog === true) {
            logger("Auto executed (cache watchdog)\n");
        }
        // If run manually by button, $argv[1] is not set (""), then log it as move button
        else if (empty($argv[1]) === true) {
            logger("Manually executed (Move button)\n");
        }
    }

    if ($cron === false) {
        // Example usage of specific arguments
        if (isset($args[0]) === true) {
            $option1 = $args[0];
            if ($cfg['debuglogging'] === 'yes') {
                logger("Option 1: $option1\n");
            }
            // Fix for Unraid v6.x that emhttp run mover without "start" parameter
        } else if (version_compare($vars['version'], '7.0.0', '<') === true) {
            $args[0] = 'start';
            $option1 = $args[0];
            if ($cfg['debuglogging'] === 'yes') {
                logger("Option 1 set to 'start' due to version < 7.0.0\n");
            }
            // For Unraid v7.2.1+, use $_POST for pressed move now button in plugin page
        } else if (version_compare($vars['version'], '7.2.1', '>=') === true) {
            if (isset($_POST['cmdStartTuneMover']) === true) {
                $args[0] = 'start';
                $option1 = $args[0];
                if ($cfg['debuglogging'] === 'yes') {
                    logger("Option 1 set to 'start' due to version >= 7.2.1\n");
                }
            }
        }

        // Combine all arguments into a single string with spaces
        $options = implode(' ', $args);

        // Example usage of $options
        if ($cfg['debuglogging'] === 'yes') {
            logger("Options: $options\n");
        }
    } else {
        $options = "start";
        logger("Cron + options: $options");
    }

    // $options, moverNice and moverIO are the only values interpolated into the
    // mover command line, and all three come from fixed sets: age_mover's own
    // command list, and the two priority dropdowns on the settings page.
    // Anything else is rejected rather than handed to a shell.
    $allowedCommands = ["start", "stop", "softstop", "pause", "resume", "status", "reset", "debug"];
    if (in_array($options, $allowedCommands, true) === false) {
        logger("Refusing to run mover: unrecognised command '$options'");
        exit();
    }

    // age_mover's own commands act on the run in progress, so the running check below (for start and reset) must not
    // refuse them, and Unraid's old mover, which Move now may start, has none of them
    if (in_array($options, ["softstop", "pause", "resume", "status", "debug"], true) === true) {
        passthru("/usr/local/emhttp/plugins/ca.mover.tuning/age_mover $options", $rc); // nosemgrep
        exit($rc);
    }

    if ($options === "start") {
        refuseWithoutSettings();
    }

    [$niceLevel, $ioLevel] = moverPriority();

    if ($options !== "stop") {
        clearstatcache();
        // not mt_move_running: an empty pid file lets a start through, as age_mover's lock takes it over
        $pid = @file_get_contents("/var/run/mover.pid");
        if (($pid !== false && $pid !== '') || mt_scripts_held() === true) {
            logger("Mover already running");
            if ($cron === true) {
                resumePaused();
            }
            exit();
        }
    }

    // a stop of with_scripts' chain or of a Mover Tuning run goes to age_mover whatever Move now starts: Unraid's stop knows
    // no hold, and drops a Mover Tuning run's pid file while it runs (7.4.1's never signals it; mover.old's waits 2 s)
    $tuningStop = $options === "stop" && (mt_scripts_held() === true || mt_tuning_run() === true);
    // Check if Move Now button follows plug-in filters
    if ($cfg['movenow'] === "yes" || $tuningStop === true) {
        $mover_str = "/usr/local/emhttp/plugins/ca.mover.tuning/age_mover";
    } else {
        if (version_compare($vars['version'], '7.2.1', '<') === true) {
            $mover_str = "/usr/local/sbin/mover.old";
        } else {
            $mover_str = "/usr/local/sbin/mover";
        }
    }

    if ($options === "stop") {
        logger("ionice $ioLevel nice -n $niceLevel $mover_str stop");
        passthru("ionice $ioLevel nice -n $niceLevel $mover_str stop"); // nosemgrep
        exit();
    }

    // names the run in its log; age_mover then logs to syslog itself, as the watchdog's cron line discards output
    if ($watchdog === true) {
        putenv("MOVER_RUN_METHOD=cache watchdog");
    }

    if ($cron === true || $watchdog === true || $cfg['movenow'] === "yes") {
        //exec("echo 'running from cron or move now question is yes' >> /var/log/syslog");

        if ($cfg['movingThreshold'] >= 0 or $cfg['fillupThreshold'] >= 0 or $cfg['age'] === "yes" or $cfg['sizef'] === "yes" or $cfg['sparsnessf'] === "yes" or $cfg['filelistf'] === "yes" or $cfg['filetypesf'] === "yes" or $cfg['beforeScript'] !== '' or $cfg['afterScript'] !== '' or $cfg['testmode'] === "yes") {
            $age_mover_str = "/usr/local/emhttp/plugins/ca.mover.tuning/age_mover";
            if ($options === "start") {
                logger("Starting Mover Tuning ...");
            }
            //exec("echo 'about to hit mover string here: $age_mover_str' >> /var/log/syslog");
            logger("ionice $ioLevel nice -n $niceLevel $age_mover_str $options");
            runMover("ionice $ioLevel nice -n $niceLevel $age_mover_str $options");
        }
    } else {
        //exec("echo 'Running from button' >> /var/log/syslog");
        //Default "move now" button has been hit.
        // a start of the original mover gets the before and after scripts too, as a Mover Tuning run does
        $scripts = "";
        if ($options === "start") {
            scriptEnv();
            $scripts = "/usr/local/emhttp/plugins/ca.mover.tuning/with_scripts ";
        }
        logger("ionice $ioLevel nice -n $niceLevel $scripts$mover_str $options");
        runMover("ionice $ioLevel nice -n $niceLevel $scripts$mover_str $options");
    }
}

// before the cron gates, which would read default.cfg's moverDisabled and parity in place of the saved settings
if ($force === true || $share === true || $cron === true) {
    refuseWithoutSettings();
}

if ($force === true) {
    forceMove();
    exit();
}

if ($share === true) {
    moveShare();
    exit();
}

// the cache watchdog is a separate opt-in trigger: it runs with the schedule disabled (the settings page warns)
if ($cron === true && $cfg['moverDisabled'] === 'yes') {
    logger("Mover Tuning schedule disabled");
    exit();
}

// only a scheduled run waits for a parity check or rebuild: Move now, the cache watchdog and the CLI always run
if ($cron === true && $cfg['parity'] === 'no' && resyncRunning() === true) {
    logger("Parity Check / rebuild in progress.  Not running scheduled mover");
    exit();
}

startMover();

?>