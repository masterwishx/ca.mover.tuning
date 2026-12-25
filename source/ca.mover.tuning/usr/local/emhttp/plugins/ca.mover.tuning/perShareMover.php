<?PHP
// No #!/usr/bin/php line here: php-fpm prints it as text into a page that includes this file unbuffered
/* Copyright 2005-2023, Lime Technology
 * Copyright 2012-2023, Bergware International.
 *
 * This program is free software; you can redistribute it and/or
 * modify it under the terms of the GNU General Public License version 2,
 * as published by the Free Software Foundation.
 *
 * The above copyright notice and this permission notice shall be included in
 * all copies or substantial portions of the Software.
 */
?>
<?PHP
#---------------------------------------------------------------------------------------------------------------------
#This section was adapted from "Wrapper.php" and includes an adapted "parse_plugin_cfg()" function.
$docroot = $docroot ?? $_SERVER['DOCUMENT_ROOT'] ?? '';
$docroot = $docroot === '' ? '/usr/local/emhttp' : $docroot;
require_once __DIR__ . '/cfg.php';
/** The share page's settings: each key of default.cfg, empty (Use global) unless the share file saved it; $share gets its read */
function parse_share_cfg($plugin, $shareName, &$share = null)
{
    global $docroot;
    $cfg = mt_cfg_file("$docroot/plugins/$plugin/default.cfg");
    // a setting the share file has not saved is Use global (empty), as age_mover reads it, not the shipped default
    $cfg = is_array($cfg) === true ? array_fill_keys(array_keys($cfg), '') : [];
    $share = mt_cfg_file("/boot/config/plugins/$plugin/shareOverrideConfig/$shareName.cfg");
    return is_array($share) === false ? $cfg : array_replace_recursive($cfg, $share);
}
/** A share override's own Synchronize, by cfg_read's rules: '' when it follows the global one, null when unreadable or empty */
function mt_override_sync($overrideFile)
{
    $cfg = mt_cfg_file($overrideFile);
    // a run leaves such a share out (age_mover's createFilteredFilelist)
    if (in_array(mt_cfg_state($cfg, $overrideFile), ['unreadable', 'empty'], true) === true) {
        return null;
    }
    return ($cfg['moverOverride'] ?? '') === 'yes' ? ($cfg['synchronizeCache'] ?? '') : '';
}
/** A settings page's notice, %s the file: $templates' text for mt_cfg_state of $read, mt_cfg_file's read of $file */
function mt_cfg_notice($read, $file, $templates)
{
    $template = $templates[mt_cfg_state($read, $file)] ?? '';
    if ($template === '') {
        return '';
    }
    return "<p class='notice'>" . sprintf($template, htmlspecialchars($file, ENT_QUOTES | ENT_SUBSTITUTE)) . "</p>";
}
/** Apply's attributes: off when $read, mt_cfg_file's read of the form's file, is false; lock stops Unraid turning it on */
function mt_apply_lock($read)
{
    return $read === false ? " class='lock' disabled" : '';
}
#---------------------------------------------------------------------------------------------------------------------
/** Whether a share name from the request names an existing share; rejects anything that could be a path */
function mt_share_exists($shareName)
{
    if (is_string($shareName) === false || $shareName === '' || $shareName[0] === '.' || strpbrk($shareName, "/\\\0") !== false) {
        return false;
    }
    return is_file("/boot/config/shares/$shareName.cfg");
}
/** The pid a pid file names, read as cfg.sh reads one: its first line's digits */
function mt_pid_in($pidFile)
{
    return preg_replace('/[^0-9]/', '', explode("\n", (string)@file_get_contents($pidFile), 2)[0]);
}
/** The arguments of live process $pid; [] when none */
function mt_pid_args($pid)
{
    $args = $pid === '' ? '' : (string)@file_get_contents("/proc/$pid/cmdline");
    return $args === '' ? [] : explode("\0", $args);
}
/** Whether the hold names a live with_scripts: cfg.sh scriptsHolder's rule, less its parent exception (it never runs mover.php) */
function mt_scripts_held()
{
    return preg_grep('#(^|/)with_scripts\z#', mt_pid_args(mt_pid_in('/var/run/mover.with_scripts.pid'))) !== [];
}
/** The pid of the live mover the pid file names, by cfg.sh's isMoverPid rule; '' for none or a stale file */
function mt_mover_pid()
{
    $pid = mt_pid_in('/var/run/mover.pid');
    return preg_grep('#^(.*/)?(age_|share_)?mover(\.old)?\z#', mt_pid_args($pid)) !== [] ? $pid : '';
}
/** Whether a live process's arguments are a Mover Tuning run's, by age_mover's isTuningPid rule: the CLI link too */
function mt_tuning_args($args)
{
    return preg_grep('#^(.*/)?age_mover\z#', array_slice($args, 0, 2)) !== [];
}
/** Whether the pid file names Unraid's own live mover: no Mover Tuning run, nothing from the plugin's folder */
function mt_unraid_run()
{
    $args = mt_pid_args(mt_mover_pid());
    return $args !== [] && mt_tuning_args($args) === false
        && preg_grep('#/ca\.mover\.tuning/#', $args) === [];
}
/** Whether a move runs: the pid file names a live mover, or with_scripts holds the moves between its steps */
function mt_move_running()
{
    return mt_mover_pid() !== '' || mt_scripts_held() === true;
}
?>