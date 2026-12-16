# Changelog

## Unreleased

- Read the plugin config in PHP as age_mover reads it (379da35)
- Keep the settings as written through Apply (c2a5003)
- Say only what the notify call and the page renderer test do (c81c816)
- Move nothing on a plugin config that cannot be read (e2fe242)
- Keep the plg's migration markers in step with what was saved (5c8e8d8)
- Send the plugin's PHP notification from one place (5063011)
- Keep Unraid's update.php copy out of Codacy, and fix the pre-PR audit's findings (cf249fa)
- Notify when Apply saves nothing, and keep a lock failure apart in Defaults (bcbbdcd)
- Keep the update.php copy's header to two lines (a4df5aa)
- Hold one config lock while Apply or a run writes the config (e0dcba8)
- Test that a first install, with no config, writes one (71e5acb)
- Say which removed file cfg_state calls missing (570d9c9)
- Test that no notification goes out when no share is left out; name Apply in the default.cfg error (8d41bce)
- Notify once a run for shares left out; Apply keeps Run once on a config with no settings (63e1dff)
- Read a config once to tell its state; sync and default.cfg follow suit (7e7caea)
- Apply on a config with no settings saves default.cfg's settings too (28c1aec)
- Leave a config the plg's install step cannot use as it is (a5fb873)
- Refuse a saved config that holds no settings, as one that cannot be read (3294d16)
- End the stand-in copy's sleep with it, and keep it off the test's output (52283c5)
- Let the review rule count real steps in CI as well as on Unraid (c5aacd8)
- Wait for the pause's log line and the copy's release, not one read (bff8c9d)
- Test that a Pause during an rsync copy holds it within the watcher's seconds (5bbfc57)
- Wait in the copy watcher without a sleep child (d0874aa)
- Check a fresh copy's xattr in the hardlink group move, and that no note follows a failed one (aebc88b)
- Take the folder in the changes file's place away after the warning, so a note retried after it would be recorded (861028b)
- Count moves and dated syncs for the free-space warning in awk again, and check only a sync for want of a recorded copy for a copy already there (9bdedfe)
- Give a primary folder its source folder's date after the attributes of a copy already there, and test the age filter before a sync for want of a recorded copy (c2f5d22)
- Leave out a sync note a failed write cut short, keep a tab that ends a name in the free-space check, and check the planner's totals for an unrecorded sync (e15fd81)
- Give the age_mover tests 20 minutes in CI, as both logging passes now take about 10 (8a3d05d)
- Test a Primary conflict with an edit of its Secondary copy's size and another date (9a682fa)
- Drop the changes a failed merge left with the record a move cannot note, check that a stop ends the paused copy, and test the share loop's access times against the sync mark (d62eecc)
- Take in Test Mode the file an earlier row's simulated transfer put at a name before what is there, and check that a folder gets its source's xattrs (fe3afdf)
- Give the folders of an unrecorded sync their source's dates, which rsync --backup leaves out, and copy a row whose name is too long for the kept suffix without one (8193776)
- Keep the source of a name joined to a copy on the primary that cannot take its attributes, count a kept file that cannot be put back as a conflict, and test the access time setting and a pool's record key (bdb4153)
- Update contributors section in README with improved image formatting (2f95215)
- End a copy watcher whose run is stopped alone, hold a Moved Only warning for the run's totals, and keep the source when the copy on the primary cannot be linked for any reason but no hard links (50d2698)
- readme update (5481fbe)
- End the copy watcher with the run that started it, and before a stop during a copy onto the primary ends the run (ba3ebcb)
- Send the warnings for a sync record or flash copy that cannot be removed as notices too, saying to resynchronize (6ed399b)
- Send the unreadable sync record warning as a notice too, remove a record a move could not update, keep a file that arrives where an unrecorded sync copies, and stop test mode at a file an earlier row puts on the way (9bef916)
- Give a primary folder the source folder's mode, owner and date for a file already there too, say a move whose copy cannot take the source's attributes keeps both, and check a moved folder's date (312a5af)
- Give a copy already on the primary the source's xattrs too before a move removes the source, let a folder whose mode the primary refuses still take its file, and say the next run syncs only the held-back files the age filter now lets through (4b41ae8)
- Give a copy already on the primary the source's owner and mode before a move removes the source, and let a folder whose owner the primary refuses still take its file (ee7e968)
- Check that a copy written during the transfer keeps its inode, and that a share's Synchronize off holds under a global on (95c10fc)
- Check that a folder gone before its turn counts as vanished, and keep a different array copy for the dated-sync warning (9fa2e7a)
- Land a lone file on a pool with no hard links by a rename that replaces nothing, and say a restart goes back to the flash copy (19a5807)
- Say a run renews the flash copy for a move of a recorded file only, and tighten four tests (b268f89)
- Answer Codacy and CodeFactor on the test helpers (f006a12)
- Keep a record of the copies a sync makes on the secondary storage (20020ec)
- Name the tests' list of other file systems fstypes, so a list of mounted paths can sit beside it (f55866c)
- Start no move once a soft stop is asked for while forgetrecord changes the record, and remove its stop file (449489e)
- Keep a copy whose file a pool's root ZFS dataset not mounted may hold, and list datasets when a pool's file system cannot be read (499f8f3)
- Keep a copy whose file a ZFS dataset not mounted may hide on any of the share's pools, not only the primary (06bf83a)
- Stop at a soft stop before each key drop of another pool's copies, leaving the share's line as it was (5bc493a)
- Stop at a soft stop also while the removal reads a share's keys, before it acts on any (788dbbb)
- Drop another pool's keys also when the new folder has no birth time, and stop at a soft stop while checking copies gone from both storages (ebde0a8)
- Give the planner the keys it leaves out on its stdin instead of a copy of the record, which could fail to be written (6653e04)
- Plan without the keys of another folder's copies the run could not drop while the flash drive's copy stays, and tell a pipe test's timeout from a read (50b0d24)
- Keep a share's copies and keys when its folder on the primary has no birth time, which cannot tell it from a folder made anew (77ddad8)
- Plan and remove stale copies in Test Mode from the record a real run would have: without the keys its start drops, and with the files it synchronizes (2553c20)
- Check the record for Unraid's mover after the Before script, keep the keys of names Unraid's move leaves on the source, and read a Test Mode move's keys as dropped in its prune (7857a8b)
- Remove the record's copy on the flash drive before dropping the keys of another folder, and check that the pipe is never read instead of timing the run (2a86969)
- Stop the per-share Move while another move runs, whatever the log write does (87bff5b)
- Keep a recorded key on another folder only for the same file, before the planner too, and check the record in share_mover with its own Test Mode (51d49d0)
- Keep the copies of files not in a share's folder when the record names no origin, and of files on a ZFS dataset not mounted, canmount=off too (b9efed1)
- Keep the copies of a share's files not in the folder they were synchronized from, on another pool or one made anew (f1e81fd)
- Keep the copies of files on a ZFS dataset not mounted or recorded before a new primary pool, and leave the record alone in Test Mode (48bdddf)
- Send the sync record warnings that ask for a delete or a resynchronize as notices too (a20872e)
- Check that a run that could not restore the sync record keeps its copy on the flash drive when it moves no file (8068eab)
- Keep a Remove stale copies Run once that a run reset after the page loaded (11f70c4)
- Add a Remove stale copies on Secondary setting (669c3b3)
- Keep a copy made after its sync, and never read a record left in a folder found untrusted (660f680)
- Drop lost copies from the sync record before the plugin runs Unraid's move (56dd26d)
- Remove the copy on the secondary storage of a synchronized file deleted or renamed on the primary (ed2c84d)
- Take a move's record keys out before its transfer, and hold moves a restart would undo (1b1a019)
- Move a cache:prefer share's files back from its secondary pool, not only from the array (cd48047)
- Read no mounts list as nothing mounted in the tests' mountpoint stand-in, so test_share_mover runs alone (2b10392)
- Check that a move from the secondary keeps the copy already on the primary as the same file (4191695)
- Walk shares whose primary has no folder of them, and make the folder for moves onto the pool (99d3309)
- Drop the staged rebalance chain the planner no longer writes (99344b7)
- Test the staged-chain edge cases on plain move rows (5ff5053)
- Move a cache:prefer share's files to its pool instead of syncing them (c6d6760)
- Rebalance: cache:no shares go to the array, never /mnt/none (f73a24b)
- Copy the sync record to the flash drive at each array stop (3c3dd6c)
- Hold two of beta's sync tests to the modification-time rule (edf1d99)
- Sort the file list below its header (d32e94b)
- Synchronize files younger than the age filter; the filter decides moves only (1ff374c)
- Shorten the sync help and correct its claims (050f0e5)
- Mark a test's sync settings as read by the move step (ef5b5cf)
- Hold beta's Unraid's-move sync test to the new move rule (90fc231)
- Leave the keys a run drops out of the move step's record lookups (1643fa7)
- Move synchronized files off the pool with the Move tool, and keep Resynchronize once after a failed copy (9f05d95)
- Guard test_share_mover's rm of the CLI cases' folder with ${T:?} (4070f44)
- Read only a process's program or script as age_mover (d1775ed)
- Read age_mover alone as a Mover Tuning run's argument too (67095cb)
- Tell a Mover Tuning run by an argument that ends in /age_mover (3218206)
- Give the share Move's move files and folders alone (cf5f981)
- Move synchronized files before Unraid's mover on the forced move and Move Now (3145c50)
- List folders in the share Move, as Unraid's mover does (25ba30c)
- Run the after script whatever ends the run, and hold the moves across with_scripts' steps (ce89486)
- Let the plugin's stop, soft stop and status reach with_scripts' steps (f61e57a)
- Send a stop of an age_mover run started by its CLI link to age_mover's stop (48504ec)
- Hold two mover.php syslog tests to beta's start line (b690ee9)
- Read a stale mover.pid as no run, by the lock's live-mover rule (98dbbcf)
- Let the page and mover.php see with_scripts' hold, and route Mover Tuning stops to age_mover (83c99e6)
- List the copies Synchronize left before the sync record, once, and remove none of them (259ef0d)
- Leave the snapshots out of the ignored files' size when a skip-list line names a path inside a .zfs (6ed55ca)
- Hold test_snapdir's pool case to beta's planner (ed37287)
- Leave a ZFS dataset's snapshots out of every walk (a5e53f2)
- Clear a stale mover.pid on install and removal through the pid lock (bda2e18)
- End the copy watcher on a stop line its read takes as it times out (5882ef2)
- Name the status file by its path in the new test_stops case, as the stop case above it does (f11a6cf)
- Give each status writer its own temporary file (6e9695c)
- Run the planner's group pass when shares age files by different times (bd673e0)
- Key hardlink groups on device:inode and mtime; hold lastCacheSync only without the record (dcda778)
- Keep a share named with a space readable too, and say rsync's /./ in the comment (5ea45df)
- Keep the share name after rsync's /./ in the debug package's log lines (c8990fe)
- Let same_copy decide a moved source's copy again, with the nanosecond check beside it (7c76ff2)
- Remove a moved source only when unchanged to the nanosecond, and take a renamed name's copy off the primary (a8b9d01)
- Keep every source when a file gains or changes a name during its move (b9594c9)
- Tell of a copy only when the destination holds the file as planned, through one copyOf check (9eb70b6)
- Skip ZFS snapshots in the rename search, and tell of a copy only when the destination holds the file as planned (c2d1b1a)
- Test that a name gone before its copy gets no copy line; drop installNoReplace's copy check, as every name there has one (d842019)
- Take a name's copy back off its destination when the name leaves the source during its move, while the file keeps a name (f7bbbcc)
- Say in the README that Moved Only sends the not-mounted notice too, for a run that moves something (4024113)
- Unmount /mnt/user0 in test_start's stopped-array case (fc03559)
- Say in the README that only Notify Yes sends the not-mounted notice, that a partly left-out hardlink group is neither copied nor moved, that empty files are not in the old-copies list, and when a stopped move's after script runs (85ca10f)
- Document the not-mounted skip, the old-copies list, the stops that reach with_scripts and five sync edge cases in the README (1c07e32)
- Skip a share whose pool or array is not mounted instead of advising to remove its settings (2cb2d3d)
- Give the two share-loop stale-copy cases the share's own record line (53f69b9)
- End the run at a stopped test file even when its processes cannot be listed: kill the file's own bash too (d577abc)
- Stop a run whose test file runs too long, after printing its processes, and test stale-copy removal after the real share loop (38abd24)
- Move the stale-copy cases from test_sync_record.sh to their own test_stale_copies.sh, unchanged (3b1a2a9)
- Move a hardlink group whole when its names are in shares with other settings, and hold it whole when they would go different ways (767b362)
- Say in the README which filters keep a misplaced file where it is (4da3eda)
- Call Rebalance shares Move misplaced files, and say in its help what it moves (45c080e)
- Say in RELEASING.md that a refresh takes a clean merge in place of a hand resolution (272066a)
- Reuse a promotion conflict's resolution made by hand on release/stable at each refresh (be349d8)
- Name the Secondary pool in the separate-copies hardlink message (13429e8)
- Never let a misplaced file replace a different file on a Secondary pool (10783f9)
- Move misplaced files with rsync whatever the Move files tool (2660991)
- Test that the early folder read skips kept rows and reads a moved empty folder (dbb7cd7)
- Read every source folder's date before the first transfer (80cdb6c)
- Count each copy as a change to every folder above the file (528f725)
- Keep folder dates when files move one at a time (94bcc22)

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

## 2026.11.07a (beta)

- feat: Pause and Resume on Main and the Mover Tuning tab while files move. (chodeus)
- feat: Rsync copies pause at once; the move tool pauses after the current file. (chodeus)
- feat: The next scheduled run or the cache watchdog resumes a forgotten pause. (chodeus)
- feat: View or download any run's log from the Mover Tuning tab. (luuvasara)
- fix: Turbo write is now restored after a Soft Stop. (chodeus)
- fix: On Unraid before 7.2.1, mover softstop and status now work during a run. (chodeus)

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

## 2026.10.17a (beta)

- fix: Mover runs no longer cause a kernel call trace on Unraid 7.2.8. (chodeus)
- fix: .plg improvements. Reinstalls, rollbacks and betas now really replace the plugin's files. (chodeus)

## 2026.10.17

- fix: Mover runs no longer cause a kernel call trace on Unraid 7.2.8. (chodeus)
- fix: .plg improvements. Reinstalls, rollbacks and betas now really replace the plugin's files. (chodeus)

## 2026.10.11a (beta)

- fix: Name each step of a run in the progress rows
- fix: Shorten the cache watchdog's tooltip
- Use strict comparisons in the PHP scripts (3bb78fd)
- fix: update age_mover command descriptions and add new commands in README
- fix: update link in README for mover operation documentation
- feat: add new screenshot assets for filters, help, options, and settings

## 2026.10.11

- fix: Name each step of a run in the progress rows  (masterwishx - Thanks to chodeus for the PRs)
- fix: Shorten the cache watchdog's tooltip.
- Use strict comparisons in the PHP scripts.
- fix: update age_mover command descriptions and add new commands in README.
- fix: update link in README for mover operation documentation.
- feat: add new screenshot assets for filters, help, options, and settings.

## 2026.10.03a (beta)

- fix: The "Deciding the action" log line now counts only real files.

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
