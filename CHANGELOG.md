# Changelog

## Unreleased

- fix: With Synchronize on, a file you delete, move or rename in a share no longer shows again at its old name. (chodeus)
- fix: A run never removes a synchronized copy that its share shows. (chodeus)
- feat: Synchronized copies are now kept out of the share, in .mover_tuning_copies on their disk or pool. (chodeus)
- feat: The next run takes the copies already in a share out of it, for the files still on Primary. (chodeus)
- feat: When a pool is lost, its synchronized files come back with the new Restore synchronized files button. (chodeus)
- feat: A run warns when a share misses synchronized files because their pool is lost. (chodeus)
- fix: A move with Rsync no longer replaces a file on the array with a folder of the same name. (chodeus)

## 2026.12.31a (beta)

- fix: With Synchronize on, a file you delete, move or rename in a share no longer shows again at its old name. (chodeus)
- fix: A run never removes a synchronized copy that its share shows. (chodeus)
- feat: Synchronized copies are now kept out of the share, in .mover_tuning_copies on their disk or pool. (chodeus)
- feat: The next run takes the copies already in a share out of it, for the files still on Primary. (chodeus)
- feat: When a pool is lost, its synchronized files come back with the new Restore synchronized files button. (chodeus)
- feat: A run warns when a share misses synchronized files because their pool is lost. (chodeus)
- fix: A move with Rsync no longer replaces a file on the array with a folder of the same name. (chodeus)

## 2026.12.29

- fix: A run no longer leaves symbolic links and their folders behind; it moves them as links. (chodeus)
- fix: Synchronize now copies symbolic links too, as links. (chodeus)
- fix: The old copy of a synchronized file is now removed when a folder takes its name, so the folder's files can follow. (chodeus)
- feat: A new filter, Ignore symbolic links (off by default), leaves links where they are; set it globally or per share. (chodeus)

## 2026.12.28a (beta)

- feat: A new filter, Ignore symbolic links (off by default), leaves links where they are; set it globally or per share. (chodeus)

## 2026.12.26a (beta)

- fix: A run no longer leaves symbolic links and their folders behind; it moves them as links. (chodeus)
- fix: Synchronize now copies symbolic links too, as links. (chodeus)
- fix: The old copy of a synchronized file is now removed when a folder takes its name, so the folder's files can follow. (chodeus)

## 2026.12.26

- feat: A Stop button on Main and the Mover Tuning tab ends a Mover Tuning run once the current file is done. (luuvasara)
- feat: Improved debug package detail for cache watchdog. (chodeus)
- fix: On Unraid 7.4, mover stop now fully ends a run or a share's Move, and the after script still runs. (chodeus)
- fix: On Unraid 7.4, Pause now holds a forced move and Move Now without the filters when their files are small. (chodeus)
- fix: After age_mover stop (and mover stop before Unraid 7.2.1), nothing moves any more once it says "mover: stopped". (chodeus)
- fix: After you stop a run, the cache watchdog waits an hour before it starts another. (chodeus)
- fix: Stop while disks are emptied now ends the run after the current file, not after the whole share folder. (chodeus)
- fix: A Run once setting resets when its work is done, even if you stop the run in a later step. (chodeus)
- fix: A share's Move takes symbolic links again. (chodeus)
- fix: Shares with an apostrophe, a backtick or a $ in their name now move. (chodeus)
- fix: A log folder with a space in its name no longer stops every move. (chodeus)
- fix: A share whose Unraid settings file is empty or damaged is now skipped, with a notice. (chodeus)
- fix: Files that a Mac leaves on the flash drive (._share.cfg) no longer give a notice that a share was not moved. (chodeus)
- fix: On Unraid 6, a run with Move files tool set to Move now moves files. (chodeus)

## 2026.12.25c (beta)

- fix: On Unraid 7.4, mover stop during a copy no longer leaves parts of the run behind until a reboot; they also showed wrong progress for later runs. (chodeus)
- fix: With Move files tool set to Move, age_mover stop (and mover stop before Unraid 7.2.1) no longer says "mover: stopped" while the current file still moves. (chodeus)

## 2026.12.25b (beta)

- fix: On Unraid 7.4, Pause now holds a forced move and Move Now without the filters when their files are small; before, files kept moving while the page said paused. (chodeus)
- fix: On Unraid 7.4, mover stop now also ends a share's Move after the current file; before, it moved on after "mover: stopped" and left turbo write on. (chodeus)
- fix: On Unraid 7.4, mover stop now also ends a run's copy, then its after script runs; before, the copy went on beside the script, or the script never ran. (chodeus)
- fix: On Unraid 7.4, the cache watchdog now waits its hour after mover stop ends a forced move or a share's Move, too. (chodeus)
- fix: After age_mover stop (and mover stop before Unraid 7.2.1), a busy server no longer moves more files once it says "mover: stopped". (chodeus)
- fix: A share's Move takes symbolic links again; since 2026.12.18 they and their folders stayed behind. (chodeus)
- fix: On Unraid 6, a run with Move files tool set to Move now moves files; before, it moved none. (chodeus)

## 2026.12.25a (beta)

- feat: The debug package shows the cache watchdog's state: the hour it waits after a stop, and each pool's next try. (chodeus)
- fix: Shares with an apostrophe, a backtick or a $ in their name now move; before, most stayed where they were and the log did not say so. (chodeus)
- fix: A log folder with a space in its name no longer stops every move. (chodeus)
- fix: A share whose Unraid settings file is empty or damaged is now skipped, with a notice; before, Move misplaced files could move its pool files to the array. (chodeus)
- fix: Files that a Mac leaves on the flash drive (._share.cfg) no longer give a notice that a share was not moved. (chodeus)

## 2026.12.24a (beta)

- feat: A Stop button on Main and the Mover Tuning tab ends a Mover Tuning run once the current file is done. (luuvasara)
- fix: Stop while disks are emptied now ends the run after the current file, not after the whole share folder. (chodeus)
- fix: A Run once setting resets when its work is done, even if you stop the run in a later step. (chodeus)
- fix: After you stop a run, the cache watchdog waits an hour before it starts another. (chodeus)

## 2026.12.18

- feat: Synchronize records its copies, so a renamed file or one copied in with an old date syncs again. (chodeus)
- feat: Remove stale copies on Secondary (on by default) removes a synced copy once its pool file is deleted or renamed. (chodeus)
- feat: Copies made before this version are only listed, per share, in /boot/ca.mover.tuning/old-copies.txt, to check before deleting. (chodeus)
- feat: A run sends the problems it finds before its moves, then one summary at its end; Unraid no longer drops either. (chodeus)
- feat: A notification with one problem names it, and from Unraid 7.2 View opens that run's log. (chodeus)
- fix: Synchronize no longer waits for the age filter, and synced files now leave the pool with Move Now, a share's Move and the forced move. (chodeus)
- fix: Rebalance shares is now Move misplaced files: it returns files to the storage their share uses, without spreading them across disks. (chodeus)
- fix: Folders that files move into take their source folder's date, and folders they leave keep theirs. (chodeus)
- fix: Hardlinked files no longer fail each run with "Expected N files, got M": a linked group moves whole or stays put. (chodeus)
- fix: A share whose pool or array is not mounted is skipped with a warning, and the log says when the last sync date is held. (chodeus)
- fix: Runs leave ZFS snapshot folders (.zfs) out. (chodeus)
- fix: Stop and Soft Stop also stop a forced move, Move Now and a share's Move, and a killed run no longer blocks moves until a reboot. (chodeus)
- fix: An unreadable or empty config moves nothing and sends an error, and Apply and a running mover no longer overwrite each other's settings. (chodeus)
- fix: With Move Size set, empty folders move by their age, and smaller misplaced files of a cache:yes share wait below its moving threshold. (chodeus)

## 2026.12.18a (beta)

- feat: A notification with one problem names it ("1 problem: /mnt/fast is not mounted: its shares were skipped."), as Unraid's bell shows only that line. (chodeus)
- feat: From Unraid 7.2, View in a run's notification opens the log that run wrote; once the log is deleted, it says why. (chodeus)
- fix: When a run leaves the last sync date as it was (a pool not mounted, a file not synchronized), the log now says so, and why later runs synchronize the same files again. (chodeus)

## 2026.12.17a (beta)

- feat: Problems a run finds before its moves, such as a pool not mounted, are sent before the moves start, and again at its end. (chodeus)
- fix: A run now sends one notification at its end, as Unraid drops a second one in the same second: what moved, how many problems, then a short line for each. (chodeus)
- fix: A run's notifications show "Mover Tuning" as their event (Discord's title), so the cache watchdog's and the run's no longer drop each other. (chodeus)
- fix: Old copies are looked for per share, so a pool that is not mounted no longer stops the list for every share. (chodeus)
- fix: old-copies.txt marks a pool file paired with more than one listed copy: compare before deleting. (chodeus)

## 2026.12.16b (beta)

- fix: Folders that files move out of now keep their dates. (chodeus)
- fix: With Move Size set, empty folders now move, by their age. (chodeus)
- fix: A hardlinked file stays put while the age or Move Size of any of its shares keeps it, in every cache mode. (chodeus)
- fix: Move Size also keeps smaller misplaced files of a cache:yes share below its moving threshold, as the age already did. (chodeus)

## 2026.12.16a (beta)

- feat: Synchronize records its copies, so a renamed file or one copied in with an old date syncs again. (chodeus)
- feat: Remove stale copies on Secondary (on by default) removes a synced file's copy once it is deleted or renamed on the pool. (chodeus)
- feat: Copies made before this version are not removed, only listed in /boot/ca.mover.tuning/old-copies.txt. (chodeus)
- fix: Synchronize no longer waits for the age filter: new and edited files are copied at the next run. (chodeus)
- fix: Synchronized files now move off the pool with the Move tool, the forced move, Move Now without the filters and a share's Move. (chodeus)
- fix: Rebalance shares is now Move misplaced files: it moves files off storage a share does not use, and never spreads them across disks. (chodeus)
- fix: Move misplaced files sends cache:no shares to the array, and moves a cache:prefer share's files back from its secondary pool. (chodeus)
- fix: Move misplaced files always uses Rsync, so a cache:no share's files no longer stay on a pool with "Did not arrive" every run. (chodeus)
- fix: A misplaced file no longer replaces a different file on a Secondary pool. (chodeus)
- fix: Folders that files move into now take their source folder's date, not the time of the move. (chodeus)
- fix: Hardlinked files across two ZFS datasets, or shares with other settings, no longer fail each run with "Expected N files, got M". (chodeus)
- fix: A hardlinked group that its shares would move different ways stays put, with one log line. (chodeus)
- fix: A hardlinked file that gains or loses a name while it moves keeps its links, and no copy of the removed name is left behind. (chodeus)
- fix: A share whose pool or array is not mounted is skipped, with a warning notice when Notify sends warnings. (chodeus)
- fix: Runs leave ZFS snapshots out (the .zfs folder of a dataset with snapdir=visible). (chodeus)
- fix: Stop and Soft Stop also stop a forced move, Move Now without the filters and a share's Move; the after script still runs. (chodeus)
- fix: A mover.pid left by a killed run no longer counts as a running move until a reboot. (chodeus)
- fix: An unreadable or empty plugin config now moves nothing and sends an error notice, instead of running on the defaults. (chodeus)
- fix: Apply and a running mover no longer overwrite each other's settings. (chodeus)

## 2026.12.07

- feat: The cache watchdog retries early when a backing-off pool is nearly full, at most once an hour. (PilaScat, chodeus)
- fix: A file hardlinked before its move starts waits for the next run instead of being stored twice. (stuhby, chodeus)
- fix: A run sets the sync date only in the settings it synced with, so a share set back to cache:yes still syncs its older files. (chodeus)
- fix: Run once settings edited by hand now go back to No after the run, and the log names each one. (chodeus)
- fix: Move Size and Sync Size say MiB on the settings pages and in the log, as the plugin counts them. (chodeus)
- fix: Hand-edited settings with spaces around them, Windows line ends or a BOM now read as the settings page shows them. (chodeus)
- fix: A hand-edited size, threshold or age the mover cannot use is logged and left out instead of ending the run. (chodeus)
- fix: A skip file list path holding & or | no longer damages the config. (chodeus)
- fix: The Mover Tuning Debug Package no longer runs the plugin config as a script. (chodeus)

## 2026.12.03a (beta)

- feat: The cache watchdog retries early when a backing-off pool is nearly full, at most once an hour. (PilaScat, chodeus)
- fix: A file hardlinked before its move starts waits for the next run instead of being stored twice. (stuhby, chodeus)
- fix: A run sets the sync date only in the settings it synced with, so a share set back to cache:yes still syncs its older files. (chodeus)
- fix: Run once settings edited by hand now go back to No after the run, and the log names each one. (chodeus)
- fix: Move Size and Sync Size say MiB on the settings pages and in the log, as the plugin counts them. (chodeus)
- fix: Hand-edited settings with spaces around them, Windows line ends or a BOM now read as the settings page shows them. (chodeus)
- fix: A hand-edited size, threshold or age the mover cannot use is logged and left out instead of ending the run. (chodeus)
- fix: A skip file list path holding & or | no longer damages the config. (chodeus)
- fix: The Mover Tuning Debug Package no longer runs the plugin config as a script. (chodeus)

## 2026.11.27

- perf: Faster in-use file checks: file leases replace fuser where the system supports them. (coppit)
- perf: Logging costs much less, and almost nothing when it is off. (coppit)
- perf: Large moves run faster, with fewer hardlink lookups and top folder checks. (chodeus, coppit)
- fix: Apply now changes the mover schedule to the saved settings. (chodeus)
- fix: File names holding $, <, : and similar characters now move; the filename check is removed. (chodeus)
- fix: A file name holding < or > no longer breaks notifications before Unraid 7.2. (chodeus)
- fix: Clean empty ZFS datasets keeps a dataset until everything in it has moved. (chodeus)
- fix: Clean empty folders keeps the folder of a failed move, and on Yes the share's top folder. (chodeus)
- fix: Turbo write is now restored when a move is stopped, Move Now included. (chodeus)
- fix: Move Now no longer reads Unassigned Devices mounts or runs text from a share name. (chodeus)
- fix: Test mode's folder cleanup and turbo write lines now match what a real run does. (chodeus)

## 2026.11.26b (beta)

- No changes to the plugin since 2026.11.26a: README updates and release workflow fixes only. (masterwishx, chodeus)

## 2026.11.26a (beta)

- perf: Faster in-use file checks: file leases replace fuser where the system supports them. (coppit)
- perf: Logging costs much less, and almost nothing when it is off. (coppit)
- perf: Large moves run faster, with fewer hardlink lookups and top folder checks. (chodeus, coppit)
- fix: Apply now changes the mover schedule to the saved settings. (chodeus)
- fix: File names holding $, <, : and similar characters now move; the filename check is removed. (chodeus)
- fix: A file name holding < or > no longer breaks notifications before Unraid 7.2. (chodeus)
- fix: Clean empty ZFS datasets keeps a dataset until everything in it has moved. (chodeus)
- fix: Clean empty folders keeps the folder of a failed move, and on Yes the share's top folder. (chodeus)
- fix: Turbo write is now restored when a move is stopped, Move Now included. (chodeus)
- fix: Move Now no longer reads Unassigned Devices mounts or runs text from a share name. (chodeus)
- fix: Test mode's folder cleanup and turbo write lines now match what a real run does. (chodeus)

## 2026.11.13

- fix: The Log files list now shows new logs without a page reload. (chodeus)
- fix: The Log files icons now follow the theme's text colour. (chodeus)
- fix: Updating the plugin during a move no longer hides the running mover. (chodeus)

## 2026.11.11a (beta)

- fix: Updating the plugin during a move no longer hides the running mover. (chodeus)

## 2026.11.07b (beta)

- fix: The Log files list now shows new logs without a page reload. (chodeus)
- fix: The Log files icons now follow the theme's text colour. (chodeus)

## 2026.11.07

- feat: Pause and Resume a run from Main or the Mover Tuning tab. (chodeus)
- feat: With the move tool, Pause waits for the current file to finish. (chodeus)
- feat: The next scheduled run or cache watchdog resumes a forgotten pause. (chodeus)
- feat: View or download any run's log from the Mover Tuning tab. (luuvasara)
- fix: A paused parity check or rebuild no longer blocks scheduled moves. (chodeus)
- fix: The parity help for a paused check is now translated. (chodeus)
- fix: Size left, speed and ETA now update while a file moves. (chodeus)
- fix: Turbo write is now restored after a Soft Stop. (chodeus)
- fix: mover softstop and status now work on Unraid before 7.2.1. (chodeus)

## 2026.11.07a (beta)

- feat: Pause and Resume on Main and the Mover Tuning tab while files move. (chodeus)
- feat: Rsync copies pause at once; the move tool pauses after the current file. (chodeus)
- feat: The next scheduled run or the cache watchdog resumes a forgotten pause. (chodeus)
- feat: View or download any run's log from the Mover Tuning tab. (luuvasara)
- fix: Turbo write is now restored after a Soft Stop. (chodeus)
- fix: On Unraid before 7.2.1, mover softstop and status now work during a run. (chodeus)

## 2026.11.05b (beta)

- fix: The parity help now says in every language that a paused check or rebuild does not count. (chodeus)

## 2026.11.05a (beta)

- fix: A paused parity check or rebuild no longer blocks scheduled and forced moves. (chodeus)
- fix: The size left, speed and ETA now update every 5 seconds while a file moves, not only after each file. With the move tool they step every 2 GiB. (chodeus)

## 2026.10.30

- fix: A blank Log parent folder no longer bloats the settings file and floods /var/log. (masterwishx)
- fix: The settings page now saves an empty Log parent folder as /tmp. (masterwishx)
- fix: An unusable Log parent folder now falls back to /tmp. (chodeus)
- fix: Plugin updates now change only the settings they are meant to, and save the freeing threshold in quotes. (chodeus)
- fix: Moving a single share can no longer turn on test mode for scheduled runs. (chodeus)
- fix: The debug zip now also includes logs written to /tmp. (chodeus)

## 2026.10.29a (beta)

- fix: A blank Log parent folder no longer bloats the settings file and floods /var/log. (masterwishx)
- fix: The settings page now saves an empty Log parent folder as /tmp. (masterwishx)
- fix: An unusable Log parent folder now falls back to /tmp. (chodeus)
- fix: Plugin updates now change only the settings they are meant to, and save the freeing threshold in quotes. (chodeus)
- fix: Moving a single share can no longer turn on test mode for scheduled runs. (chodeus)
- fix: The debug zip now also includes logs written to /tmp. (chodeus)

## 2026.10.17

- fix: Mover runs no longer cause a kernel call trace on Unraid 7.2.8. (chodeus)
- fix: .plg improvements. Reinstalls, rollbacks and betas now really replace the plugin's files. (chodeus)

## 2026.10.17a (beta)

- fix: Mover runs no longer cause a kernel call trace on Unraid 7.2.8. (chodeus)
- fix: .plg improvements. Reinstalls, rollbacks and betas now really replace the plugin's files. (chodeus)

## 2026.10.11

- fix: Name each step of a run in the progress rows  (masterwishx - Thanks to chodeus for the PRs)
- fix: Shorten the cache watchdog's tooltip.
- fix: Use strict comparisons in the PHP scripts.
- fix: update age_mover command descriptions and add new commands in README.
- fix: update link in README for mover operation documentation.
- doc: add new screenshot assets for filters, help, options, and settings.

## 2026.10.11a (beta)

- fix: Name each step of a run in the progress rows  (masterwishx - Thanks to chodeus for the PRs)
- fix: Shorten the cache watchdog's tooltip.
- fix: Use strict comparisons in the PHP scripts.
- fix: update age_mover command descriptions and add new commands in README.
- fix: update link in README for mover operation documentation.
- doc: add new screenshot assets for filters, help, options, and settings.

## 2026.10.03

- new: Unraid 7.4 beta support (masterwishx - Thanks to chodeus for the PRs)
- new: The log now warns when a share's Minimum free space is smaller than the largest file to move and the disk Unraid picks could run out of room.
- new: When a file does not move, the log now gives Unraid's reason, for example "No space left on device".
- new: The debug zip records the Mover Progress setting.
- new: Files that are in use are now left where they are, with a new setting to move them anyway (off by default).
- new: Added beta builds for early testing. Every release now shows how to roll back.
- new: Added Simplified Chinese (thanks to RedCatJump for the translation), and updated German, French and Russian.
- new: Add an opt-in cache watchdog that monitors cache and starts a run when the pool fills.
- new: Show the progress of a Mover Tuning run under the Move button.
- new: Add a Move order setting: oldest, largest or smallest first.
- new: Share overrides get a "Use global" choice for every setting, this becomes default, and a share's own Yes or No now always applies. No change to existing overrides.
- fix: Unraid 7.4's new mover is no longer replaced by the old one at boot or when the plugin is removed.
- fix: Hardlinked files are now moved together.
- fix: Folder moves no longer pick up files added after planning.
- fix: Notifications now only show real failures.
- fix: Forced moves follow the parity, priority and turbo write settings again.
- fix: The mover scripts are executable again after install.
- fix: Schedules now follow their settings, so updates no longer bring back a disabled or cleared schedule, and a reinstall restores them.
- fix: Defaults asks first and resets the schedules too, and Move now shows the mover as running until it finishes.
- fix: Share overrides now stay with their share.
- fix: The skip list also works for cache:prefer shares and /mnt/user paths, and Move All drops the filters of cache:yes shares only.
- fix: Fresh installs show the moving threshold (85%) and debug logging (No) the mover already uses.
- fix: Below its moving threshold, a cache:yes share with Synchronize or Rebalance keeps its files on the pool.
- fix: The sync no longer misses files: the sync size, age filter, move size and "Use CTIME" no longer skip files, and hardlinked files move and sync as one, also across shares.
- fix: Test mode keeps "Run once", Resynchronize is greyed out (and saved as No) while no share synchronizes, and large file lists plan in seconds.
- fix: Improved the before and after scripts path validation.
- fix: Settings keep quotes in text fields when saved, also on Unraid 6.9, and the share settings page accepts only existing share names.
- fix: "Clean empty ZFS datasets" is greyed out, and saved as No, unless "Clean empty folders" is on.
- fix: Corrected settings behaviours where the behaviour did not align with its setting or tooltip.
- doc: The test mode, age and sparseness texts now say when the original mover still runs and which way files move.
- doc: Removed moveNow.php, unused since 2024
- doc: warnings updated
- fix: The "Deciding the action" log line now counts only real files.

## 2026.10.03a (beta)

- fix: The "Deciding the action" log line now counts only real files.

## 2026.10.01a (beta)

- doc: warnings updated

## 2026.09.30a (beta)

- new: Unraid 7.4 beta support (masterwishx - Thanks to chodeus for the PRs)
- new: The log now warns when a share's Minimum free space is smaller than the largest file to move and the disk Unraid picks could run out of room.
- new: When a file does not move, the log now gives Unraid's reason, for example "No space left on device".
- new: The debug zip records the Mover Progress setting.
- fix: Unraid 7.4's new mover is no longer replaced by the old one at boot or when the plugin is removed.

## 2026.09.29a (beta)

- new: Files that are in use are now left where they are, with a new setting to move them anyway (off by default). (masterwishx - Thanks to chodeus for the PRs)
- new: Added beta builds for early testing. Every release now shows how to roll back.
- new: Added Simplified Chinese (thanks to RedCatJump for the translation), and updated German, French and Russian.
- new: Add an opt-in cache watchdog that monitors cache and starts a run when the pool fills
- new: Show the progress of a Mover Tuning run under the Move button
- new: Add a Move order setting: oldest, largest or smallest first
- new: Share overrides get a "Use global" choice for every setting, this becomes default, and a share's own Yes or No now always applies. No change to existing overrides.
- fix: Hardlinked files are now moved together.
- fix: Folder moves no longer pick up files added after planning.
- fix: Notifications now only show real failures.
- fix: Forced moves follow the parity, priority and turbo write settings again.
- fix: The mover scripts are executable again after install.
- fix: Schedules now follow their settings, so updates no longer bring back a disabled or cleared schedule, and a reinstall restores them.
- fix: Defaults asks first and resets the schedules too, and Move now shows the mover as running until it finishes.
- fix: Share overrides now stay with their share.
- fix: The skip list also works for cache:prefer shares and /mnt/user paths, and Move All drops the filters of cache:yes shares only.
- fix: Fresh installs show the moving threshold (85%) and debug logging (No) the mover already uses.
- fix: Below its moving threshold, a cache:yes share with Synchronize or Rebalance keeps its files on the pool.
- fix: The sync no longer misses files: the sync size, age filter, move size and "Use CTIME" no longer skip files, and hardlinked files move and sync as one, also across shares.
- fix: Test mode keeps "Run once", Resynchronize is greyed out (and saved as No) while no share synchronizes, and large file lists plan in seconds.
- fix: Improved the before and after scripts path validation.
- fix: Settings keep quotes in text fields when saved, also on Unraid 6.9, and the share settings page accepts only existing share names.
- fix: "Clean empty ZFS datasets" is greyed out, and saved as No, unless "Clean empty folders" is on.
- fix: Corrected settings behaviours where the behaviour did not align with its setting or tooltip.
- doc: The test mode, age and sparseness texts now say when the original mover still runs and which way files move.
- doc: Removed moveNow.php, unused since 2024

## 2026.09.19

- new: Added full localization across the plugin, including mover-tuning settings, scheduling, share options, notifications, accessibility text, and command-line guidance. (masterwishx - Thanks to chodeus for the PRs)
- new: Added Full Russian, German, and French language support for the plugin interface.
- new: Added English translations for all labels, descriptions, inline help, and troubleshooting messages.
- new: Added localized threshold warnings and range-adjustment messages while preserving existing behavior.
- new: Added version-specific guidance for Unraid 7.2.1, including updated scheduler details and mover command usage.
- new: Notifications now follow the configured GUI language for configuration, validation, sync, cleanup, startup, and completion events.
- new: Dynamic notification details (filenames, options, elapsed time) are preserved, with English fallback when translations are missing.
- new: Added a localized "Mover Tuning Notification" label.
- fix: Transfer completion is now verified more reliably before reporting success.
- fix: Sync timestamps no longer update when transfers fail.
- fix: Hardlink groups are handled safely, preventing partial moves and validating all linked filenames.
- fix: Filenames with special characters, separators, quotes, or path-like text are now validated correctly.
- fix: Successful and failed transfers are tracked separately, with accurate counts and clear failure details.
- fix: Mover reporting now distinguishes successful, skipped, incomplete, vanished, and failed items.
- fix: Post-operation verification ensures moves and syncs are only reported as successful after destination arrival and source removal.
- fix: Remaining-work tracking is now based on verified results.
- fix: Folder-only move and sync plans are processed correctly.
- fix: Non-numbered, disk-prefixed storage paths remain eligible for processing.
- fix: Improved skip-list handling, file-type filtering, and numbered array-disk detection.
- fix: Sync status no longer advances after unsuccessful transfers.
- fix: Notifications and logs now show separate totals for successful and unsuccessful items.
- fix: Move and sync reporting now includes verified folders and transferred size.
- doc: Reorganized inline help for test mode, validation, filtering, options, logging, and support links.
- doc: Improved wording, punctuation, terminology, and formatting throughout the plugin's help content.
- doc: Updated notification wording for clarity and standardized test-mode vs normal completion messages.
- doc: Corrected English text for mover failure and success notifications.

## 2026.09.07

- fix: Improved skip-list matching to prevent similarly named shares or unrelated paths from being incorrectly included. (masterwishx - Thanks to chodeus for the PRs fix)
- fix: Added support for skip lists that use Windows-style line endings.
- fix: Improved reporting of skipped paths and file types, including clearer per-path exclusions and more accurate total size calculations.
- fix: Reduced inconsistencies in how skipped-content sizes are calculated.
- fix: Prevented unattended storage balancing from moving items that are marked as skipped.
- fix: Improved cache fill-up threshold calculations for more accurate mover decisions.
- fix: Corrected projected pool-usage calculations when evaluating files marked for cache retention or preference.
- fix: Ensured planned moves consistently account for their net impact on pool usage.
- fix: Adjusted file-processing order so cache-retained files are handled oldest first, while other modes keep their existing order.
- fix: Improved consistency when determining which files should be moved as pool usage changes.
- fix: Added escape_find_path() to correctly escape backslashes and left-bracket characters before paths are added to find-path filters.
- fix: Accounted for both shell evaluation and GNU find path-glob matching when processing skip-list paths.
- fix: Added a filter for ignored directories before appending the star-slash suffix.
- fix: Retained content-filter behavior after appending the star-slash suffix to ensure directory nodes and their contents are handled correctly.
- fix: Cache-retained and hidden file sizes are now measured in exact bytes instead of rounded values, so the mover no longer over-estimates the space they use.
- fix: Pool size on non-ZFS pools is now calculated the same way the usage percentage is measured, so thresholds trip where the settings page says they will.
- fix: The pool filesystem type is now detected once per pool per run instead of repeatedly for every share and folder.
- fix: Per-share overrides now start from the global settings, so a share that does not override a setting is no longer affected by the previous share's override.
- fix: A warning is now shown when the freeing threshold is set above the moving threshold, and the wording explains what that combination actually does.
- fix: The per-share settings page now saves and reads the same setting names the mover uses.
- fix: On the per-share page, the last-access and last-change time options no longer lock each other out.
- fix: Share names are now validated and escaped when moving a single share from the share page.
- fix: The mover's run-state file is now always cleaned up when a run is skipped or stopped, so a later run is not blocked.
- fix: Schedule entries are validated before being written, so an invalid entry can no longer break the root crontab.
- fix: The debug package now collects all retained mover logs instead of only today's, and adds pool sizing details.
- fix: The debug package now hides file names in the mover action lists and in the plugin's own logs.
- fix: The debug package now records whether the mover was really running, and runs started from the web button are reported as "web button" instead of "unknown".
- fix: Removed unused code, corrected internal config key names, and fixed the README note that said the threshold warnings only appear in test mode.
- fix: Threshold dropdowns on the mover and share settings pages now update dynamically when the moving threshold changes.
- fix: Available options are constrained so freeing thresholds stay at or below the moving threshold, while Move All thresholds stay above it.
- fix: Previously saved values outside the valid ranges are adjusted and clearly flagged with warnings.
- fix: Threshold controls refresh immediately when related settings change.

## 2026.08.29

- fix: Improved mover threshold evaluation by using projected pool usage instead of raw cumulative file size. *(masterwishx)*
- fix: Ensured accurate pool-usage tracking across file filtering, move planning, and mover execution.
- fix: Corrected threshold evaluation so mover decisions reflect true projected pool usage.
- fix: Corrected decision logic for all share modes, including "yes", "prefer", and "only".
- fix: Increased consistency in threshold checks and usage calculations during mover operations.
- fix: Improved reliability when generating and processing mover file lists and action lists.
- fix: Improved after-script result handling so the correct exit status is captured and logged reliably. *(Thanks to chodeus for this PR fix)*

## 2026.08.21

- fix: Improved detection of how scheduled and manual mover runs are initiated. *(masterwishx)*
- fix: Added safer checks to prevent multiple mover processes from running simultaneously.
- fix: Updated command validation to accept only supported mover commands.
- fix: Improved startup behavior and process-tracking reliability.
- fix: Removed unsupported empty-directory move handling.
- fix: Updated usage information to reflect only supported commands.
- new: Web-triggered mover operations now run fully in the background to keep the interface responsive. *(masterwishx — Thanks to chodeus for this PR fix)*
- new: Command-line mover operations continue to wait for completion.
- fix: Redirected mover output and improved execution-status logging for better reliability.
- fix: Added validation for mover commands and priority settings before execution.
- fix: Stop operations continue to run synchronously.
- fix: Updated post-install setup to consistently provide the `age_mover` command instead of `mover`. *(Thanks to chodeus for helping to fix)*

## 2026.08.15

- fix: Safer handling of filenames with spaces and special characters in processTheMoves(). *(masterwishx - Thanks to Joly0 for this PR fix)*
- fix: Removed unsafe eval; rsync now runs through a proper Bash array for stable execution.
- fix: Improved dry-run output to better reflect real rsync behavior.
- fix: Reworked empty-folder cleanup for more predictable and reliable results.
- fix: Added clear handling when no source files are available.
- new: Faster and safer path normalization using Bash substitution.

## 2026.06.24

- new: Improved detection of how mover tuning was started, giving clearer identification of cron, CLI, or web-triggered runs. *(masterwishx)*
- new: Added a readable "Run by" entry in startup logs for easier troubleshooting.
- fix: Unified logging format across CLI, web UI, and scheduled runs for consistent output.
- fix: Enhanced debug log readability for mover-related operations.
- fix: Corrected missing syslog output for non-cron mover runs (CLI and Web UI now log properly).

## 2026.06.05

- new: Added a new option "Share size calculation" in Mover Tuning, helping avoid slow scans on large or busy shares. *(masterwishx)*
- new: Cache reserved-space logic now respects the share-size calculation setting.
- new: Improved log messages for missing shares or pool folders, with a hint to clean unused shares via the *Shares → Clean Up* button.

## 2026.04.01

- new: Adjusted wildcard pattern detection logic in file filtering operations. *(masterwishx)*
- new: Added handling of wildcard patterns in ignored file entries, wildcards now exclude matching files recursively without size tracking. *(Joly0)*
- new: Enhanced help text for the "Ignore file types" feature with clearer wildcard pattern examples and improved formatting.

## 2026.03.21

- fix: Corrects the share-root path check to properly clean top-level folders during array → cache moves. *(masterwishx)*
- fix: Resolves an infinite loop in the empty-folder cleanup logic by fixing the parent-directory stop condition during array → cache moves. *(atipapp)*

## 2026.02.27

- new: Smarter empty-folder cleanup — now removes only truly empty parent folders after a move, with improved tracking and safety checks. *(masterwishx)*
- new: Added protection for ZFS datasets and ".placeholder" files to avoid deleting system-critical or intentionally preserved folders.
- new: Split cleanup logic into per-folder and top-level share cleanup for clearer, more predictable behavior.
- fix: Improved mover logging with clearer messages for file vs. folder actions and more accurate end-of-run summaries.
- fix: Updated mover scheduling logic for Unraid 7.2.1+, including better enable/disable handling and compatibility with older "mover.cron" setups.
- fix: Strengthened error handling in cron updates with clearer success/failure reporting and safer fallback behavior.
- new: Increased reliability of empty-folder cleanup, especially for deep directory structures, ZFS datasets, and other edge-case scenarios.

## 2026.02.21

- fix: Resolved syslog spam by refactoring mover logging to honor "LOGMODE" and "DEBUGMODE" settings. *(masterwishx)*
- new: Added ZFS mountpoint checks to suppress rmdir errors and safely skip ZFS-backed directories during cleanup.
- new: Improved UI with season-aware New Year notice, dynamic year rendering, and updated icon styling.
- new: Enhanced logging options in the UI ("File (and Syslog)" vs "File Only") for clearer behavior.
- fix: Updated copyright and README year ranges to 2025-2026.
- fix: Corrected top-folder cleanup to use the share's actual top-level path.
- fix: Improved sparseness filtering and numeric formatting for clearer file listings. *(Ben64)*

## 2025.12.26

- fix: Added mutual-exclusion between CTIME/ATIME and age-based controls with automatic initialization. *(masterwishx)*
- new: Collapsible CLI help panel with toggle to reveal/hide command details.
- new: Added dismissible New Year notice and dynamic plugin year rendering across the UI.
- new: Expanded inline help for logging, debug, top-folder, and related options.
- fix: Wording, spacing, and layout refinements for improved clarity.

## 2025.12.21

- fix: Refactored mover workflow and file list logic for cleaner code. *(masterwishx)*
- fix: Fixed variable expansion issue in file list checking to prevent word-splitting/empty-string errors. (Thanks to RyanWarwick)
- fix: Enhanced mover scheduling workflow with updated binary path references.
- fix: Improved symlink creation logic and plugin messaging for better consistency.
- fix: Migration added to update existing scheduled tasks to use the mover start command with migration logging.
- new: UI updated with version-aware guidance, duplicated CLI help panels, and responsive styling.

## 2025.12.13

- fix: Fixed Firefox button responsiveness issue where clicking did not trigger the mover. *(masterwishx)*
- new: New mover control UI with Start button, spinner, status text, and wrench indicator that reflects running state; disables while running and re-enables on errors.
- new: DOMContentLoaded-driven flow with immediate status checks and polling to detect completion and refresh the page.
- fix: Improved error handling, failure counter, and cleanup on page unload to avoid polling leaks.

## 2025.12.10

- new: Added version-aware help text for CLI commands. *(masterwishx)*
- new: Implemented safety checks during installation to prevent conflicts with running processes.
- fix: Enhanced installation and removal workflows with comprehensive cleanup and restoration logic.
- doc: Clarified CLI usage instructions and mover command guidance for end-users.

## 2025.12.09

- new: Added support for Unraid 7.2.1+, handling breaking changes so Mover Tuning works alongside the native mover while remaining compatible with older versions. *(masterwishx)*
- new: Configurable Mover Tuning schedule input with inline help (v7.2.1+).
- new: “Move now” button to start the tuning mover from the UI and live “Mover is running” indicator.
- new: Persistent breaking-change notice banner with dismiss functionality and contextual guidance for v7.2.1+.
- new: Dual cron management — separate schedules for Unraid's native mover and Mover Tuning, with migration of legacy schedules.
- new: Version detection and conditional logic — core files and UI elements gated based on Unraid version.
- new: Post-install migration script detects old dynamix mover schedules, creates mover.tuning.cron, and renames old mover.cron.
- new: UI updates — new cron schedule field, warning if shareMoverSchedule conflicts, version-aware mover execution.
- fix: Displays current mover running state and updates status/help text dynamically.
- fix: Version-aware cron handling; tuning cron can be saved and synchronized.
- fix: Cleanup of legacy files and configurations to prevent conflicts.

## 2025.11.28

- new: Added "Move empty folders" option to the WebUI (moveEmptyFolders="yes" by default) to control whether empty directories are moved along with files. *(masterwishx)*
- new: Automatic empty-folder cleanup for rsync, removing source directories that become empty after file moves (when enabled).
- new: Enhanced logging: Added separate logging for files and folders throughout the move process to improve visibility.
- new: Improved UI layout by removing unnecessary style wrappers and adding informational icons.
- new: Added responsive WebGUI behavior by removing "narrow" CSS classes from multiple select elements, improving styling consistency for Mover.tuning and Share.tuning pages.
- new: Updated filter logic in createFilteredFilelist() to properly handle inclusion/exclusion of empty folders.
- new: Updated and clarified Test Mode warnings and notification behavior.
- fix: General bug fixes and minor improvements.

## 2025.11.23

- new: Added support for moving empty folders from primary storage when the mover runs. *(masterwishx)*
- new: Added automatic disk-emptying using code from the stock Unraid mover after custom mover operations.
- new: Added event-aware Discord notifications for releases, PRs, issues, workflow runs, and manual triggers.
- new: Added per-share ATIME option.
- new: Added folder-aware tracking and explicit file vs. folder markers in status, statistics, and action output.
- new: Added FILETYPE column to the file list to distinguish folders from files.
- new: Added error handling for CRLF to LF line-ending conversion when processing the ignore list.
- new: Added external status badges to the README.
- fix: Improved warning styling, safer path handling, and updated example file-path text.
- fix: Debug run now captures stderr and uses an increased timeout.
- fix: General bug fixes and minor improvements.

## 2025.10.31

- fix: Added guard to skip cache:prefer pools when no valid secondary paths exist to avoid erroneous processing. **_(masterwishx)_**
- new: Improved handling of secondary storage in cache-prefer mode for accurate counts, presence checks, path selection and clearer error/log messages.
- new: Dynamic Test Mode warning that displays when Test Mode is enabled.
- new: Refreshed option layout, wording and help text for clearer presentation and consistency.

## 2025.10.22

- new: Test mode now defaults to "no" - moves will execute immediately unless explicitly set to test mode. **_(masterwishx)_**
- new: Per-share override support: per-share configs are detected and applied when present.
- new: Rebalance activation treats any non-"no" value as active and normalizes "run-once".
- new: Stats and headers now include unattended totals and per-share metrics.
- fix: Clarified UI help text and fixed wording.
- new: Added "run-once" option - automatically resets to "no" after execution.
- new: Improved unattended storage detection during rebalancing.
- new: Enhanced logging for attended/unattended pools.
- new: Impact: More granular control over rebalancing operations.
- new: Reads per-share configs from MOVERTUNING_OVERRIDE_CFGFOLDER/sharename.cfg.
- new: Enhanced AWK logic to apply per-share configurations.
- new: Global defaults preserved when overrides not present.
- new: Impact: Each share can have custom routing rules, preventing misrouting.
- new: Added "(ignores plugin filters)" clarifications for Force move and Move Now.
- new: Added "Run once" option for rebalance shares.
- new: Fixed duplicate wording errors.
- new: Updated help text for Unattended Storage and cache conditions.
- new: Impact: Better user understanding of filter behavior.
- new: Added unattended storage metrics: FILES_FROM_UNATTENDED, SIZE_FROM_UNATTENDED.
- new: Extended status output with per-share metrics.
- new: Improved rebalance operation logging.
- new: Impact: Better visibility into mover operations.
- new: Files are routed according to per-share configurations.
- new: Plugin paths are properly filtered and not sent to cache root.
- new: Share-specific rules prevent creation of unintended shares.
- new: Unattended storage is properly detected and handled.
- new: Fully reworked cache:prefer share path detection and handling.

## 2025.10.03

- new: Configurable blocked-filename characters with sensible defaults, persisted across runs. **_(masterwishx)_**
- new: Input and placeholders for invalid-character list and several path/script fields for clearer configuration.
- new: More accurate path-traversal and filename validation to better block unsafe paths.
- new: Improved filename and path validation to better detect and block unsafe names and traversal patterns.
- fix: Per-share sync override awareness for share-specific behavior.

## 2025.09.06

- new: Added Unraid 7.2 responsive UI support. **_(masterwishx)_**
- new: Integrated multi-language options for better usability.
- new: Implemented broad localization for some labels and help text.
- fix: Corrected cron time updates when force move is enabled.
- new: Provided a Crontab link for easier using of the force scheduler.
- new: Implemented a warning notification system when test mode is enabled, along with additional improvements for notifications.
- fix: Adjusted size calculation to correctly ignore hidden files.
- new: HTML-escaped all displayed input values for security.
- new: Set external links with safer attributes.

## 2025.08.05

- new: Updated unraid mover code from original mover for "mover start -e" command. **_(masterwishx)_**
- fix: Enhanced folder cleanup logic to prevent errors by checking folder existence before removal.
- fix: Added diagnostic logging for folder cleanup operations to improve troubleshooting.
- new: Clarified help text for the "Sync files based on maximum size?" option to specify it applies only when Synchronize or Resynchronize features are enabled.
- new: Expanded and reformatted explanatory notes for "Synchronize Primary files to Secondary," detailing conditions for file synchronization and eligibility.

## 2025.07.28

- new: Added a configurable option for global and share-only sync files based on maximum file size in MB. **_(masterwishx)_**
- new: Updated UI text to clarify size units for both moving and syncing files.
- new: Added explanatory text for the new sync size selection to guide users.

## 2025.07.27

- new: Added a "Moved Only" notification option that allows notifications only when files are actually moved. **_(masterwishx)_**
- new: Debug added for synchronize and notification modes.
- new: Introduced a "Synchronize Primary files to Secondary" setting for shares override with cache enabled, enabling selective synchronization of modified files for backup and parity protection.

## 2025.06.14

- fix: Fix age_mover is missing the "start" parameter in the cron schedule when force move is enabled. **_(masterwishx)_**
- fix: Remove renaming of "mover.cron" to "mover.cron.disabled". No longer necessary with previous version.

## 2025.06.07

- fix: Fixed "mover start" from CLI freezing before the end stage at "resetRunOnceMoverSettings" function. **_(masterwishx)_**
- fix: Fixed the mover process retrieving blank values for parent processes instead of "bash" and "crond" commands.
- new: Added a time counter feature to calculate the elapsed time during file move operations. This enhancement provides better visibility into the performance of file moves.

## 2025.06.01

- new: Added an option "Move files tool" to select the file-moving tool between Rsync and the Unraid move utility, default file-moving tool set to Rsync. **_(masterwishx)_**
- new: Introduced a new debug command "mover debug" to generate a diagnostics package for troubleshooting.
- fix: Enhanced logging and debug information for file move operations.
- fix: Updated debug package creation to copy the diagnostics ZIP to the system boot logs directory.

## 2025.05.23

- fix: Fixed "mover start" issue that was scheduled without the "start" parameter by unRaid 6.x. **_(masterwishx)_**
- new: Added "Top Folder" option for the Clean empty folders feature to remove top-level empty folders on shares.
- fix: Removed warning message when thresholds are equal and both set to 0%.
- fix: Enhanced README and plugin with clearer descriptions of plugin functionality, including expanded options and improved usage explanations.
- fix: Improved disk validation to ensure only mounted disks matching the required pattern are accepted, with clearer error messages and usage instructions.

## 2025.05.04

- fix: Fix for initialized PREFER_MOVINGPCTTHRESHOLD to 0. Thanks to AdamLeyshon for reported this issue. **_(masterwishx)_**
- new: A warning will be added when in test mode and thresholds are either identical or have a small gap between them.
- new: Debug download added that collect all data from plugin and save them to a file for debugging purposes. Thanks to Rysz from forums for the code example.
- fix: Fix issue where "shareOverrideConfig" with spaces was not working with "grep".
- fix: Fix for enabling/disabling Mover running on a schedule.

## 2025.04.24a

- fix: version number in default.cfg file. **_(masterwishx)_**

## 2025.04.24

- fix: Fix cli arguments when running "mover command" in cli mode for pass them to age_mover script or original mover. **_(masterwishx)_**
- new: Add "mover start -e diskX" option for age_mover from original mover for empty an array disk.
- new: Added "mover reset" command to reset all settings in the plugin. This will delete also override existing settings.
- new: Added a "Defaults" button in the GUI that resets all settings to their default values. This action triggers "age_mover reset" via "reset.php".
- fix: Updated plugin version handling to ensure it is stored in the config with quotes and displayed correctly in both the console and logs.
- fix: Schedule option to force move all files by unraid mover now logs output via syslog instead of being unlogged. Thanks to williechan91 for reported this issue.
- fix: Fix the calculation of PRIMARYSIZETHRESH in cache prefer cases where the threshold can become negative due to freeing thresholds without moving any files. Thanks to AdamLeyshon for reported this issue.

## 2025.04.05

- fix: Fix for Logs parent folder can be empty instead of /tmp when no value is provided. Thanks to niwmik2 from forums for reported this issue. **_(masterwishx)_**
- fix: Fixed an issue where (cache:prefer) was generating unnecessary lists for files that should remain on the primary pool.
- fix: Only generate updated filtered filelist for (cache:prefer) if we have files on secondary storage.
- new: Added Help block to the plugin page, including useful links and a donation link for support. Thanks to KluthR from forums for the code example.

## 2025.03.30

- new: Added new settings: Logs parent folder, age for mover Log,txt and List files. Thanks to Renegade605 and jimlei from forums for the idea. **_(masterwishx)_**
- fix: Log Mover Tuning plugin actions setting when set to No, will not post to syslog and Mover_tuning_xxx.log file.
- fix: Added a counter when deleting folders and datasets to speed up the counting of files after moving a large number of files. Thanks to Dor from the forums for the idea.
- fix: Ensure Folders are always deleted when setting "yes" to clean folders after moving.
- new: Added debug when deleting folders and datasets in order to get more information about the process.

## 2025.03.20a

- fix: Exclude primary storage from find in Move now button in cache:prefer share page , when moving all data from array to cache pool by unraid mover. **_(masterwishx)_**

## 2025.03.20

- fix: Added zfs cache:only share calculation when share is folder instead of dataset. Thanks to Sak from forums for the bug report. **_(masterwishx)_**
- fix: Added remove potential trailing ( /, *, /* ) characters from the skipped folder path in ignore file list path.
- fix: Fixed issue when thresholds for cache:prefer was applyed to cache:yes shares. Tnanks to Ichthus and other users from forum for the bug report.
- new: Added fillup (%) global setting threshold option and override for cache:prefer shares.
- new: Move now button in cache:prefer share page , moving all data from array to cache pool by unraid mover.

## 2025.03.11

- Fixed zfs cache pool percent calculation. Thanks to Renegade605 from forums for the bug report. **_(masterwishx)_**
- Array -> Cache (cache:prefer) now moves data to the cache pool from the array only until reaching a fillup limit of 95%.
    - Thanks to alturismo and Renegade605 from forums, who helped clarify how this feature should work.
    - Disabled override setting for mover tuning if shareUseCache="prefer" (Array -> Cache) is set.
- Format global and share settings help text descriptions add more clear description for mover thresholds.
- Fixed ignore file list path setting when folder in list file contains (left square bracket). Thanks to JamieBriers from forums for the PR and fix.

## 2025.03.04

- Added option for users can enable/disable Validation (Sanitize) check for input filenames to prevent attacks future added befor. **_(masterwishx)_**
- Fixed Debug = yes/no instead of 0/1 in mover logs.
- Fixed primary cache prefer not to move data. Set fixed moving threshold to 99% freeing threshold to 0% for skip moving.
  when chache is full set freeing to 98% to move some data. Maybe better fix will be later.

## 2025.03.01

- Fix for (*) in path when cache prefers or RebalanceShare. Thanks to (tehg) from the forums for identifying the bug. **_(masterwishx)_**
- Fix for Clean empty ZFS datset when enabled but Clean empty Folders is disabled.
- Added Sanitize check for input filenames to prevent attacks. Thanks to (AEnterprise) from forums for identifying the bug.
- Plugin icon changed.

## 2025.02.24

- Added log message when no share avalible on cache for ZFS dataset. **_(masterwishx)_**
- Added option with Notifications to Unraid GUI for error and success messages.
- Fixed issue with (') symbol in ignore File list. Thanks to JayBriers from forums.
- ATIME option is now added for based on age option.
- Debug Logging option added (To print find command and ignored folders/files)

## 2025.02.18.1752

- Check parent empty ZFS dataset for children empty datasets before destroy it. **_(masterwishx)_**
- Shell Check Fixes + speedup `if` checks.
- Better help text cosmetic with Bold and italic + added note for Test Mode and some changes in config page.
- Skip cache pool size calculation when only one share found in cache pool.
- Changed minimum threshold of used Primary (cache) space from 5% to 0%.

## 2025.02.12.1707

- Fix issue for shares with spaces.Thanks DToX_ from forums. **_(masterwishx)_**
- Add option to clean ZFS datasets.

## 2024.09.05.0222

- Fix find not finding hidden files. Thanks solidno8 from forums. [R3yn4ld]
2024.09.05.0115
- Add compatibility with unraid 7.x for share_mover [R3yn4ld]
- Fix "integer expression expected" thanks to [RonaldJerez]
- Fix "0: command not found" bugs [R3yn4ld]

## 2024.08.18

- Fix blank grep to rsync loop causing "Warning no action for; integer expected; unary operator expected" errors [R3yn4ld]

## 2024.08.17

- Fix settings override not reverting [R3yn4ld]

## 2024.08.15

- Fix ignore list reserved space double quoting (Thanks silver226) [R3yn4ld]
- Better empty folder cleaner  [R3yn4ld]
  - Rewritten to rmdir parent directory of a moved file if empty (drawbacks: will let multidirectory dirs  alive)
  - Added option to enable/disable empty folder cleaner added in Settings UI
  - UI improvements, settings sorted
- Even better cache priming (hopefully) [R3yn4ld]
  - Rewriten Ignore filelist from file and filetypes filtering functions (major)
  - Improve calculating size of filtered files and filetypes
  - Update calculation from basic/bc to numfmt. Removed bc option 
  - Added verification for not breaking hardlinks when an hardlinked file is filtered
- Added testmode to cleaning empty folder function, and a min depth of 2.
- Fixed ctime bug

## 2024.08.12

- Add bc (un)install option [R3yn4ld]
- Force test mode only on major upgrade, keep on minor. [R3yn4ld]
- Repair/optimize cache priming.
- Adding check to bc (un)installation routine
- Add bc (un)install option
- Force test mode only on major upgrade, keep on minor.

## 2024.08.11

- Allow-operation-without-array-if-multiple-pools [R3yn4ld]: Fixed fatal error bug
- Fixed error message about mover.pid and softstop file when installing the plugin or booting Unraid [R3yn4ld]

## 2024.08.10

- Better filtering with ctime=no [R3yn4ld]
- Improved Synchronization [R3yn4ld]:
  - Improve synchronization by looking for files on cache first
  - Do not count synchronized files twice (freeing/priming target were half achieved)
  - Optimize Filtering File and Decision loops regarding Rebalance and Synchronize
- Moved test mode on top of Mover Tuning Page [R3yn4ld]
- Add check for primary storage not existing (dust config files) [R3yn4ld]

## 2024.08.07

- Fix bug introduced by "Allow operation without array if multiple pools" preventing mover to run if less than 2 pools installed.
- Allow operation without array if multiple pools [R3yn4ld]. Unraid 7.0.0.beta2 may be required for this to work (6.x gui might not allow to have pool as Primary and Secondary)
- Add cleanup empty folder function[R3yn4ld]

## 2024.08.06

- Bug fixes [R3yn4ld]: 
  - Resynchronize not working for share below moving threshold.
  - Internal mover moving files from Secondary to Primary instead of syncing (you may Resynchronize to correct the effect)
- Added Resynchronize all Primary files to Secondary option [R3yn4ld]: Resynchronize all Primary files to Secondary. This will resynchronize the Primary (cached) files on both Primary and Secondary (array) so they are backed up and parity protected. All files will be synchronized again independently of modification time. This can be a long operation. Run-once setting will reset back to No after next run
- Minor bug fixes and improvements [R3yn4ld]

## 2024.08.05

- Enhance previous "Repair Primary" option. Renamed it "Rebalance shares". This will move files from shares to their primary and secondary storage if spread elsewhere. May imply moving older files from Primary->Secondary or Secondary->Primary if allowed (cache:prefer or cache:yes) to free some space.   [R3yn4ld]
- Bug fixes [R3yn4ld]

## 2024.08.04

- Unraid 7.0.0 beta2 Secondary storage Compatibility: minor enhancements (6.12 mover action naming) and... can now move between pools (tested on 7.0.0-beta2) !
- Fix find not ignoring hidden files [R3yn4ld] (Thanks to helpful-tune3401)
- Fix default Settings handling causing a "Unrary operator" bug [R3yn4ld] (thanks to Alturismo)
- Add freeing threshold option [R3yn4ld]

## 2024.08.01

- Deleted share error control [R3yn4ld]
- SoftStop improvement [R3yn4ld]

## 2024.07.30

- Update to repair broken installation from previous bugs [R3yn4ld]
- Enhance internal mover function [R3yn4ld]
- Fixed "cache=yes" shares not moving above threshold [R3yn4ld]

## 2024.07.29b

- Various bug fixes [R3yn4ld], [Freender]

## 2024.07.29

- Complete rewrite of file listing functions (find, decide to move..) [R3yn4ld]
- Internal moving/syncing engine [R3yn4ld]
- Fix an issue with inaccurate capacity when raid z1 is used. Updated zfs functions getting usage of a pool [Freender]
- Added cache mode "prefer" smart moving in "Automatic age" mode [R3yn4ld]
- Added option to "repair" Cache:Only (moving everything on share to cache) and Cache:No (moving everything on share to array) shares [R3yn4ld]
- Added option to synchronize Cache:Yes and Cache:Prefer shares to array so data are parity protected [R3yn4ld]
- Turbo write mode forcing improvement to not wake spinners if not needed [R3yn4ld]
- UI improvements [R3yn4ld]

## 2024.07.10

- Unraid 7.0.0 compatibility (/ 6.x bug?): original mover now works with "Move Now button follows plug-in filters" set to off [R3yn4ld]

## 2024.07.07

- Unraid 7.0.0 compatibility [R3yn4ld]

## 2024-06-30

- Automatic age threshold and plugin cleaning [R3yn4ld]
- Minor spelling corrections and README [Dphelan]
- Merge share skipfiletypes [Davendsai] (add/merge per share skipfilestype to global skips)
- Update Mover.tuning.page [Squid]

## 2023.12.19

- Change "while read" lines in age_mover to "while IFS= read -r" to fix trailing white spaces [Swarles]
- Fix where sometimes mover would not run to mover.old scrip [Swarles]
- Log if "share.cfg" doesn't exists to help trouble shooting [Swarles]
- Check for ca.mover.tuning.cfg file and additional logging. [Swarles]

## 2023.08.22

- Fixed Cron Job entry
- Modified ignore command to include folders [Swarles]
- Updated mover cmdline functions [Hugenbdd]

## 2023.07.03

- Add check and creation of link to new binary move location. (Allows the plugin to survive a reboot)
- Fix first time save on scheduler page. [Swarles/Yamraid 6/21]
- Change "move all" default setting to No to not confuse new installs/users. [Swarles]
- Custom mover tuning settings for individual shares. Located at “Shares>[click share]>Mover Tuning”. Includes age, size, sparseness, file list, file types, hidden files/directories, move all override. [Swarles 6/2023]

## 2023.06.21

- Fix spaces in before script file path [Swarles 6-18-2023]
- Fix spaces in after script file path [Swarles 6-18-2023]
- Fix spaces in ignore file list path [Swarles 6-18-2023]
- Add check before moving to make sure file or directory exists to avoid binary mover lstat error. [DontWorryScro 6-19-2023]

## 2023.06.16

- Fix no empty directories file
- Fix missing echo statement on hardlinks area. [Foux 6-16-2023]

## 2023.06.15

- Delete empty directories
- Add Softlink for binary mover file change if on 6.12 RC8 in install script. [CS01-HS Found 6/13]
- Add function for compatibility with RC8+ with zfs % full [a632079 - 6/3]

## 2023.05.23

- Fixed Hardlinks issue.  
- If hardlinks detected in fileslit.
   - No GUI update is available.
   - No Soft Stop available.

## 2023.05.18

- Fixed a issue where SED was seeing [] and {} inside of the filepath string, by double quoting the echo'd variable.
- Added softstop as a command to gracefully exit the mover from the command line.  Checks for a file under /var/run/moversoft.stop.  
   before sending each file to the binary mover.  Will exit the loop if the file exists and mover will stop once the current file is 
   done moving.
     Example: /usr/local/emhttp/plugins/ca.mover.tuning/age_mover softstop

## 2023.05.16

- Changed to a file list instead of piping the output from the find command to the binary mover. (excludes share mover button)
- Moved logs to /tmp/Mover/
- Supports GUI update to allow percent complete, and number of files complete. (customized files needed for this can be found in my github)
- ArrayOperation.page, nchan/parity_list

##  See previous releases for earlier notes...
