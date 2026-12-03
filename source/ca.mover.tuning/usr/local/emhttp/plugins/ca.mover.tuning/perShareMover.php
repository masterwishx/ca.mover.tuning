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
<?
#---------------------------------------------------------------------------------------------------------------------
#This section was adapted from "Wrapper.php" and includes an adapted "parse_plugin_cfg()" function.
$docroot = $docroot ?? $_SERVER['DOCUMENT_ROOT'] ?? '';
$docroot = $docroot === '' ? '/usr/local/emhttp' : $docroot;
require_once __DIR__ . '/cfg.php';
/** The share page's settings: each key of default.cfg, empty (Use global) unless the share file saved it. */
function parse_share_cfg($plugin, $shareName)
{
    global $docroot;
    $cfg = mt_cfg_file("$docroot/plugins/$plugin/default.cfg");
    // a setting the share file has not saved is Use global (empty), as age_mover reads it, not the shipped default
    $cfg = is_array($cfg) === true ? array_fill_keys(array_keys($cfg), '') : [];
    $share = mt_cfg_file("/boot/config/plugins/$plugin/shareOverrideConfig/$shareName.cfg");
    return is_array($share) === false ? $cfg : array_replace_recursive($cfg, $share);
}
/** A share override's own Synchronize, read by cfg.sh's cfg_read rules: '' when the override is off or follows the global one */
function mt_override_sync($overrideFile)
{
    // ?? also reads a file that cannot be read (false) as unset, as cfg_read does
    $cfg = mt_cfg_file($overrideFile);
    return ($cfg['moverOverride'] ?? '') === 'yes' ? ($cfg['synchronizeCache'] ?? '') : '';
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
?>