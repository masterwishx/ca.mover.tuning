# Mover Tuning

[![Codacy Badge](https://app.codacy.com/project/badge/Grade/6f52a17f3cc6448c99787e6f94fafa65)](https://app.codacy.com/gh/masterwishx/ca.mover.tuning/dashboard?utm_source=gh&utm_medium=referral&utm_content=&utm_campaign=Badge_grade)
[![CodeFactor](https://www.codefactor.io/repository/github/masterwishx/ca.mover.tuning/badge)](https://www.codefactor.io/repository/github/masterwishx/ca.mover.tuning)

[![Release](https://img.shields.io/github/v/release/masterwishx/ca.mover.tuning?style=flat-square&label=Release)](https://github.com/masterwishx/ca.mover.tuning/releases/latest)
[![Downloads](https://img.shields.io/github/downloads/masterwishx/ca.mover.tuning/total?style=flat-square&label=Downloads)](https://github.com/masterwishx/ca.mover.tuning/releases)
[![License: GPL-2.0](https://img.shields.io/github/license/masterwishx/ca.mover.tuning?style=flat-square&label=License)](LICENSE)
[![Last commit](https://img.shields.io/github/last-commit/masterwishx/ca.mover.tuning?style=flat-square&label=Last%20commit)](https://github.com/masterwishx/ca.mover.tuning/commits/master)
[![Stars](https://img.shields.io/github/stars/masterwishx/ca.mover.tuning?style=flat-square&label=Stars)](https://github.com/masterwishx/ca.mover.tuning/stargazers)
[![Unraid](https://img.shields.io/badge/Unraid-6.9.0--rc2%2B-orange?style=flat-square)](#requirements)

[![Donate](https://img.shields.io/badge/Donate-PayPal-00457C?style=flat-square&logo=paypal&logoColor=white)](https://www.paypal.com/donate/?hosted_button_id=UDXM742YK5ZV6)

## About

This is an [Unraid](https://unraid.net/) plugin that lets you fine-tune the operation of the [mover](https://docs.unraid.net/unraid-os/using-unraid-to/manage-storage/cache-pools/#using-mover).

This fork merges all [pull requests](https://github.com/R3yn4ld/ca.mover.tuning/pulls) from [R3yn4ld](https://github.com/R3yn4ld/ca.mover.tuning) after review (cosmetics, per-share skipfiletypes merge, automatic age threshold, Unraid 7.x compatibility) and adds many new features. See [CHANGELOG.md](CHANGELOG.md) for the full history.

## Requirements

**Unraid 6.9.0-rc2 or newer.** With Perl, which is part of Unraid's base distribution from 6.11.0, the mover checks whether a file is in use faster, with a Linux file lease. Unraid 7.2.1+ and the 7.4.0 are supported (see [Unraid 7.2.1 and newer](#unraid-721-and-newer)).

## Features

### When and what to move

- Only move files if the cache is getting full: *move above* a threshold of used Primary (cache) space, *free down* to a lower level, and *fill up* (Array → Cache) to a chosen level.
- Threshold lists adjust to the chosen moving threshold (freeing thresholds stay at or below it, Move All thresholds above it). A warning appears when the freeing threshold is above the moving threshold, and out-of-range saved values are corrected and flagged.
- Filter by file age ("Auto" enables smart caching), CTIME or ATIME, minimum size, sparseness, hidden files, symbolic links, file types, or a list of ignored files and folders in a text file.
- **Move order:** oldest, largest or smallest first.
- Optionally move all files from Primary → Secondary (cache:yes) shares when the pool is above a chosen percentage.
- **Cache watchdog** (opt-in): monitors the cache and starts a run when the pool reaches a trigger level.
- Optionally don't run the scheduled mover during a parity check / rebuild. A paused check or rebuild does not count, so it no longer blocks scheduled or forced moves.
- Optionally force a move of all files on a schedule, or disable the scheduled run completely.
- Files that are in use are left where they are, unless you enable "Move files that are in use".
- Choose the file-moving tool: **Move** (Unraid's built-in utility) or **Rsync**. Optionally force turbo write and set the priority of the mover process and of disk I/O.

### Shares

- Per-share overrides of the global settings (Shares → click a share → Mover Tuning). Every override has a "Use global" choice.
- Cache:prefer shares: array → cache moves up to a configurable fill-up level.
- [Move misplaced files](#move-misplaced-files) (a share's files on a disk or pool it does not use), Resynchronize and Synchronize Primary files to Secondary (with an optional maximum file size), and Remove stale copies on Secondary. "Run once" options reset themselves after the run.
- Moving between pools (Unraid 7+).
- Ignore list and ignored file types (with wildcard support) also work for cache:prefer shares and `/mnt/user` paths.
- Hardlinked files are moved and synced together.
- "Share size calculation" option to avoid slow scans on large or busy shares.

### Cleanup

- Optional moving and cleanup of empty folders, including top-level share folders.
- Cleanup of empty ZFS datasets, with protection for ZFS datasets and `.placeholder` files.

### Safety, logging and troubleshooting

- Test Mode (dry run) with clear warnings.
- **Live progress** of a run under the Move button: named steps (filtering, deciding, moving), the file being processed, size left, speed and ETA. Updated every 5 seconds while a file moves (with the Move tool, in 2 GiB steps). On Unraid 7.4 and newer, the rows show only when **Mover Progress** is enabled in Settings → Scheduler → Mover Settings (it is disabled by default).
- Verified results: a move counts as successful only after the file has arrived at the destination and is gone from the source; a sync, only after the copy matches the source in size and modification time. Successful and failed items are counted and reported separately in logs and notifications.
- **Pause** and **Resume** buttons on Main and next to "Move now" while a run moves files. An Rsync copy pauses at once; with Move, the run pauses once the current file is done. The per-share Move and the runs of the built-in mover that the plugin starts (forced move, "Move now" without the filters) pause once their current file is done; runs Unraid starts itself are left alone. The next scheduled run or a cache watchdog trigger resumes a paused run.
- **Stop** button in the same two places while a Mover Tuning run is going on, planning included. After a confirmation it runs `age_mover softstop`: the run ends once the current file is done and the after script, if you set one, has run; a paused run ends too. The next scheduled run starts a new one, or a cache watchdog trigger, an hour after the stop at the earliest. The per-share Move and runs of the built-in mover have no such button. When shares synchronize, the plugin runs Mover Tuning for them before a per-share Move or a move of the built-in mover it starts: Stop shows during that first run, and then the move after it does not start.
- Detailed logs (file only, or file and syslog), configurable log folder and log age, a Log files row that views or downloads any run's log, and a "Run by" entry showing whether the run came from cron, the CLI or the web UI.
- The log explains why a file did not move (for example "No space left on device") and warns when a share's minimum free space is smaller than the largest file to move.
- Unraid notifications: problems a run finds before its moves, in one notice as it goes on; at its end, what moved and how many problems, then a line for each problem, with "Errors Only" and "Moved Only" options. Notifications follow the GUI language.
- Optional scripts to run **before** and **after** the mover.
- Debug package (.zip) for the support thread, with file names hidden.
- "Defaults" button that asks first and then **resets** all settings, including schedules.

### Unraid 7.2.1+

- Own Mover Tuning schedule, separate from the native mover, with automatic migration of the old schedule.
- "Move now" button that shows the mover as running until it finishes.

**Languages:** English, Russian, German, French and Simplified Chinese (interface, help and notifications).

## How it works

First it checks if it's valid for this script run: there must be a cache disk present and an instance of the script must not already be running.

Next, it checks each of the top-level directories (shares) on the cache disk.
For all shares with the 'Use Cache' setting set to "prefer" or "yes", we use 'find' to create a filtered file list of that share directory.
For all shares with the 'Use Cache' setting set to "only", we use 'du' or 'zfs list' to get the total size of that share directory.
A share whose pool, or the array, is not mounted is skipped and none of its files move. The run's notice has a warning line for each pool (or the array) it finds not mounted when **Notify** is set to **Yes**, or to **Moved Only** and the run moves something.

The list is sorted by pool, "Use cache", newest file first, and file inode. This gives priority for space on the Primary pool to "cache only" shares, then to "cache prefer" shares, whose newest files move from Secondary to Primary up to the fill-up level, and last to "cache yes" shares, whose files move from Primary to Secondary in the Move order (oldest first by default).
Please note that if the age setting is set to something other than "Auto (smart cache)", this script is actually dumb: it does not check for size and free space and relies on your own calculations.
Files at the top level of the cache or an array disk (i.e. not in a share) are never moved.

The list is then processed with the chosen tool (Rsync by default, or Unraid's move utility); misplaced files move with Rsync either way, as do symbolic links whose place on the target is free.
For each file, if the file is not "in use" by any process (as detected by an exclusive Linux file lease, with `fuser` as a compatibility fallback when leases or Perl are unavailable), then the file is moved and, upon success, deleted from the source disk. Neither tool replaces a different file already on the primary storage, nor, for a misplaced file, on a Secondary pool: both copies stay and a notice counts the file. Rsync replaces no file or link on the target with a folder of that name either: what is in the folder stays where it is, and a notice counts it. Apart from that, Unraid's move never replaces a file already at the target: both copies stay and the run counts the file as not moved, unless the target is a primary pool that holds the same file, or the file leaves the primary storage of a share that synchronizes, as below. Rsync takes a file of the same size and modification time for the same file, as in its own quick check: it does not copy the file again (on the primary storage a move first gives it the source's owner, permissions and, on a pool that keeps them, extended attributes; on the secondary storage it gives that copy the source's permissions, owner and attributes), and a move removes the source. A move whose copy on the primary storage cannot take them leaves both copies, and when Mover Tuning logs its actions, its log has the error. Onto a primary pool, a file with such a copy already there moves as with Rsync whichever tool is chosen. So does a file of a share that synchronizes when something is already at its place on the secondary storage, which the move replaces when it is the file's synchronized copy (for anything else, see below). When a move of such a file fails, its copy stays recorded while it is still the one synchronized, and the run does not advance the last sync date. A file whose folder on the secondary storage leads back to its own folder, through a link on the way, stays where it is with either tool. Hardlinked files whose copies are already on one filesystem of the primary storage as separate files stay where they are with either tool: linking them would replace one of those copies. A file that gains a hardlink while Rsync moves it stays where it is, for a later run; Unraid's move moves it anyway, and the new name keeps a copy of its own where the file was. A different file on the secondary storage Rsync replaces with the source file, except on a Secondary pool for a misplaced file (above), for a sync made only because no copy is recorded, and, while the sync record can be read, a move of a file of a share that synchronizes whose synchronized copy it is not (a file such a sync left, or a copy changed by hand): that one is left, the file stays on the primary storage, and a notice counts it (for the sync, a warning, which Notify set to Errors Only does not send, nor Moved Only for a run that moves nothing). The file's copy is then no longer recorded, so once what is in the way is moved aside, a later run copies or moves the file. When Mover Tuning logs its actions, the log shows what is in the way, for up to 100 names a run. A hardlinked file with something in the way at one of its names stays whole: the notice counts each of its names, and the log shows only what is in the way. A file either tool copies keeps its permissions, ownership, extended attributes and modification time; Unraid's move also keeps the access time, while with Rsync it becomes the time of the copy. Once a run's moves and syncs are done, the folders its files arrived in, up to the share's own, take the modification time of their folders on the source, as when a whole folder is copied: files move one at a time, and each move changes the time of the folder it leaves and of the one it enters. The folders a run moves files or folders out of, or removes empty folders from, keep the time they had, which a later move of the rest hands on. A folder something else changed after the run's last change to it keeps the time of that change. With Unraid's move, which copies and removes in one call, a folder files leave keeps the time of the move if its count of entries changed during a copy, or if it holds over 10,000 entries.

A symbolic link moves as a link: the filters treat it as the small file it is (its own name, date and size), and what it leads to is neither moved nor changed with it. On the target, a link to the same path counts as the same link, whatever its date. A link never replaces a file or folder there, which can be what it leads to: both stay and a notice counts it. With Unraid's move chosen it does not replace another link either. A link to a path on one pool or disk, such as `/mnt/cache/...`, stops working once its file moves elsewhere; a link to a `/mnt/user/...` path keeps working. With **Ignore symbolic links** set to **Yes**, the links of cache:yes and cache:prefer shares stay where they are. As with the other filters, that does not hold above the **Move All** percentage, nor for the moves that use no filters: the forced move, a share's own Move Now button, Unraid's own mover, and the Move Now button when **Move Now button follows plug-in filters** is **No**.

If an error occurs while copying a file, the partial file, if present, is deleted and the operation continues on to the next file.

## Synchronize

**Synchronize Primary files to Secondary** keeps a copy on Secondary of the files that stay on Primary in cache:yes shares, parity protected when Secondary is the array. Files are still read and changed on Primary. The copies are kept out of the share, in the folder `.mover_tuning_copies` at the top of their disk or pool, which only root can open: a file you delete, move or rename does not show again at its old name. A copy that cannot be put there stays in the share, and the log says why. A share that is a ZFS dataset of its own there needs Unraid 6.12.6 or later for this, and each copy is then copied once more on that pool or disk, which takes longer. The copies are not a backup: when a file is deleted or renamed on Primary, a later run can remove its copy too (see [Stale copies](#stale-copies)).

`.mover_tuning_copies` is not a share, but Unraid lists it at the top of `/mnt/user`. A tool that runs as root and reads all of `/mnt/user`, as a backup container can, finds synchronized files twice, once in their share and once there: exclude `/mnt/user/.mover_tuning_copies`.

### What is copied

- Only files that stay on Primary after the run. **Move files based on age** and **Move files based on minimum size** decide only what moves: the files they keep on Primary are copied too.
- Files kept on Primary by the **File list path**, **Ignore file types**, **Ignore All hidden files and directories**, **Ignore symbolic links** or **Move files based on sparseness** are not copied. With **Sync files based on maximum size**, only files smaller than that size are.
- A symbolic link is copied as a link, without what it leads to.
- Files of cache:prefer shares are never copied: the mover moves them back to Primary. If Primary already holds the same file, as one an earlier version copied, the mover removes the copy on Secondary when it moves that file.
- A file is copied when it changed since the last sync, or, whatever its date, when no copy of it is recorded (a renamed file, or a new one copied in with an old date) or when it no longer matches its recorded copy (a file replaced by one with an old date). **Resynchronize all Primary files to Secondary** checks the files again, whatever their date, and replaces a copy on Secondary whose size or modification time differs. Its **Run once** stays set for one more run after a run in which a copy failed.
- The names of a hardlinked file in several shares are copied together when any of those shares would copy it, even when another of them has a smaller **Sync files based on maximum size**. When some of its names are left out (by the ignore list, a filter, or a share the run does not list), the file is neither copied nor moved. Nor is a file whose names are in shares that would move or copy them different ways: to different storage, by different cache modes, or one from its share's Primary and one from storage its share does not use. When those shares differ only in thresholds, the file moves or stays whole, as one of them decides; it stays when the age or minimum size of any of them keeps it.
- A run does not check whether the copy of an unchanged recorded file is still on Secondary: a copy removed another way comes back when its file changes, or with **Resynchronize**.
- No sync or move replaces a file you edited on Secondary after a [Restore](#restore) put it back there, as long as the sync record can be read. A file copied only because no copy of it is recorded never replaces something else already at its place on Secondary, and no sync replaces a file at the place of a folder on its way there. That is left as it is and, when Mover Tuning logs its actions, the log names it (at most 100 names a run, then how many more). Move it aside on Secondary to copy the file; until then, while the sync record can be read, a move of the file leaves it on Primary too.

### The sync record

- Mover Tuning records the copies it makes. The record is kept in RAM, with a copy on the flash drive. A run renews that copy when the record changed and the copy is about a day old, or when the run moves a synchronized file or stops tracking one; each array stop renews it too. An array stop during a run leaves it as it is, or removes it once that run has moved a synchronized file or stopped tracking one. After a crash, the record goes back to that copy, so files synchronized since then can be synchronized again.
- When the record starts anew, or from that copy, it first takes in the copies in `.mover_tuning_copies` that it does not name. A run without a record (the first one, for example) checks every other file once, which can take as long as a Resynchronize. Nothing then says which pool the copies are from, so each copy whose file is gone from Primary goes back into its share, but for those that a run keeps ([Stale copies](#stale-copies)). A copy at whose name the share shows another file stays in `.mover_tuning_copies`, and the log counts these.
- While Unraid empties an array disk (Settings → Global Share Settings → Emptying disk(s)), a run synchronizes the files whose copies are on that disk to another one, as Unraid moves only what the shares show. Copies that stay there, such as those of files gone from Primary, are counted in the log and a notice: look through them before you format or remove the disk.
- When you uninstall Mover Tuning, the copies stay in `.mover_tuning_copies`, and the uninstall names the disks and pools that hold some.
- If the record cannot be read when a run starts, that run picks files by date only (or all of them, with Resynchronize) and records nothing. If it cannot be updated during a run, the run still copies what it picked but records no more. Either way, once a run then moves a file, the record is removed before any run reads it again, and that run starts it anew. Set Resynchronize to **Run once** if a run warns that it cannot read the record.
- While the record's copy on the flash drive cannot be removed, a run removes no copy of a file gone from Primary.
- The forced move, the Move Now button when **Move Now button follows plug-in filters** is **No**, and a share's own Move Now button run Unraid's mover, which leaves on Primary a file whose copy is already on Secondary. So, after the before script, Mover Tuning first moves the files of the cache:yes shares that synchronize (for a share's button, that share alone), as a run moves them but whatever the filters and thresholds; in Test Mode, it only logs them. It synchronizes nothing, moves no misplaced file, removes no stale copy and resets no Run once setting. When it is stopped or cannot start, or another move is running, Unraid's mover does not start, and the syslog says so.

### Stale copies

When a synchronized file is deleted or renamed on Primary, a later run removes its copy from `.mover_tuning_copies` (**Remove stale copies on Secondary**), also when its share is deleted or no longer synchronizes. The copy of a file that something else moved off Primary, as Unraid's own mover does, goes too, whatever their number. The folders on Secondary that this leaves empty go too, all but the share's own.

A run never removes a copy the share shows, as one an older version left there. While its file is on Primary, the run takes the copy out of the share. Otherwise it leaves the copy as the share's file: the log names at most 100 of these a run, and later runs name the rest. A notice counts those that did not change since their sync: delete those of files you deleted or renamed. One that changed may be a new file you saved at that name, or the file itself, moved there.

When the share shows something else in the copy's place (a folder at its file's name, or a file or link where its folder was), the copy is in the way of that on Secondary: a run takes it out of the share, and a later run removes it. One that cannot be taken out, as one changed since its sync, stays, and the log and a notice of each run say so until it is gone.

These copies are kept too:

- a copy whose file is on another mounted pool, or on the array when Secondary is a pool, while its share synchronizes;
- a copy whose file cannot be checked, as on a failing pool, until a later run can check it;
- every copy of a share none of whose synchronized files is left on Primary, when the run cannot tell that its pool is still the one they were synchronized from;
- every copy of a share when more than 100 of its synchronized files, or more than 10 and over a tenth of them, are gone at once with their copy still in `.mover_tuning_copies`;
- every copy of files gone from a pool whose `lost+found` folder holds something, as a repair of its file system may have put them there;
- a copy whose file is still on Primary when its share no longer synchronizes there (Synchronize is turned off, the share has another Secondary, or it stays on its pool): it goes once its file is moved or deleted, and each run's log counts these;
- every copy of a share that is deleted or no longer synchronizes there, when the run cannot tell that its pool is still the one they were synchronized from. Each run's log says so.

For the second to the fifth, the log and a notice say so. For the fourth, fifth and sixth, setting **Remove stale copies on Secondary** to **Run once** removes them. While a pool or the array a share uses is not mounted, or a share's settings cannot be read, no copy of that share is removed.

**Run once** goes back to **Yes** after the run, even one that skipped some shares: set it again for those. Test Mode, a fatal error or a stop before the copies are removed leaves it set, as does a run that cannot read the sync record, cannot update it before it has gone through the copies, or cannot remove its copy on the flash drive. If the setting cannot be written back, it stays set and the log says so.

With **No**, no copy is removed. When Mover Tuning logs its actions, the log names the copies kept (at most 100 names a run, then how many more), with no notice. A copy whose file cannot be checked, one that cannot be taken out of the way of what took its place, or a share with none of its synchronized files left on Primary, still gets the warning and notice it gets with **Yes**.

Copies made before Mover Tuning kept a sync record are in no record, so they stay in the share, and no run removes them. Once after the update, for the cache:yes shares that synchronized before, a run lists in `/boot/ca.mover.tuning/old-copies.txt` each non-empty file on Secondary with no file at its name on a pool but the size and modification time of a file of its share at another name there, as the copy of a renamed file has; a share whose storage is not mounted then is looked at by a later run. A warning notice says how many, when **Notify** sends warnings. It removes none: check each pair and delete the old copies yourself. A pool file paired with more than one listed file is marked on each of their lines: compare each with it before deleting. It looks for renamed files: a copy of a file deleted since is listed only when another file of its share has the same size and modification time.

### Restore

When a pool is lost, the shares no longer show the files that were only on it. While a share misses a synchronized file, and the pool it was on is removed, not mounted or made anew, each run names the share in its log, and in its notice when **Notify** is set to **Yes**, or to **Moved Only** and the run moves something.

**Restore synchronized files** (Settings → Scheduler → Mover Tuning), or `age_mover restorecopies`, puts them back: each copy in `.mover_tuning_copies` whose file its share does not show goes back into the share, on the disk or pool it is on. The notice at the end says how many did.

- If the pool is only not mounted, mount it instead: its files are still there. Once it is back, the shares show its files again, and a file you edited after a restore stays on Secondary, whatever changes on the pool: the log names it and a notice counts it until you move one of the two aside.
- Every copy still there comes back, also that of a file you deleted or renamed: one gone since the last run, or one that a run kept ([Stale copies](#stale-copies)), as with **Remove stale copies on Secondary** on **No**. A file that was never synchronized, or that changed since, is not in the copies or is there as it was at its last sync.
- Nothing is replaced. A copy whose file the share still shows stays where it is. One that cannot go back stays too, and the log says why: something else is in the place of its folder, or its share is gone (create the share again, then restore again).
- It does not start while a move runs, or while the array is stopped. `age_mover softstop` ends it after the file in hand, and restoring again does the rest. In Test Mode it only logs what it would put back.

## Move misplaced files

A share's file is misplaced when it is on a disk or pool that is neither the share's Primary nor its Secondary storage (Shares → click a share → Primary storage and Secondary storage). This happens when you change a share's Primary or Secondary storage after it holds files, or when an app or script writes to a disk or pool path, such as `/mnt/disk3/<share>`, instead of `/mnt/user/<share>`. The share still shows the file, but it takes space there, and from Unraid 7.0, Unraid's own mover does not move it.

With **Move misplaced files** set to **Yes** or **Run once** (Settings → Scheduler → Mover Tuning), a run moves them with Rsync, whatever the **Move files tool**:

- cache:yes shares: to Secondary.
- cache:prefer shares: to Primary up to its fill-up level (**Fill up/prime up to this level of used Primary space**), then to Secondary.
- cache:only and cache:no shares: to Primary.

Some of the share's filters keep a misplaced file where it is:

- Age and minimum size, for every share. Minimum size keeps files only: an empty folder goes by its age.
- The ignore list, ignored file types, hidden files and symbolic links, for cache:yes and cache:prefer shares only.

A cache:yes share above its **Move All** percentage moves them whatever the filters. Moving misplaced files does not spread files across disks: for a file that goes to the array, the share's allocation method picks the disk. The log calls the disks and pools it moves from "unattended storage".

## Changelog

Release notes for every version are in [CHANGELOG.md](CHANGELOG.md). Each release on the [Releases](https://github.com/masterwishx/ca.mover.tuning/releases) page lists its notes, its install URL, and how to roll back to the release before it.

## Installation

You can download and install plugins with [Community Apps](https://unraid.net/community/apps/c/plugins).

Or paste a URL into Plugins > Install Plugin:

- Stable: `https://raw.githubusercontent.com/masterwishx/ca.mover.tuning/master/plugins/ca.mover.tuning.plg`
- Beta, for trying changes before they reach the stable release: `https://raw.githubusercontent.com/masterwishx/ca.mover.tuning/beta/plugins/ca.mover.tuning.plg`

### Unraid 7.2.1 and newer

Starting with Unraid 7.2.1, Mover Tuning is separated from the built-in Unraid mover:

- "Move Now" in Mover Settings and "Move" on the Main page run the **built-in Unraid mover**.
- "Move Now" in Mover Tuning → Options runs the **Mover Tuning mover** (`age_mover`).
- To stop the built-in mover from running on its own schedule, set its schedule to Disabled in Mover Settings.
- Use the **Mover Tuning schedule** in the plugin settings to schedule Mover Tuning instead. On install, an existing mover schedule is migrated automatically.
- The built-in Unraid mover can still be started on a schedule with the "Force move of all files on a schedule" option.
- In the command line, `age_mover --help` shows the plugin commands. `mover --help` calls the built-in Unraid mover.

## Configuration

You'll find the settings on the Mover Tuning page within Settings - [Scheduler](https://docs.unraid.net/unraid-os/manual/additional-settings/#scheduler). The page is split into sections:

| Section | What you can set |
| --- | --- |
| **Plugin Settings** | Disable the plugin's schedule, cache watchdog and its trigger level, Mover Tuning schedule, Test Mode (dry run), logging, debug logging and notifications, log folder, log files (view or download) and log retention, parity check behavior, mover and disk I/O priority, force move of all files on a schedule, before/after scripts. |
| **Filters** | Whether "Move now" follows the plugin filters, thresholds (move above, free down, fill up), age, move order, CTIME/ATIME, minimum size, sync maximum size, sparseness, ignore list file, ignored file types, hidden files, symbolic links, and "Move All" for cache:yes shares above a pool percentage. |
| **Options** | Force turbo write, move files tool, move files that are in use, move/clean empty folders, clean empty ZFS datasets, share size calculation, Synchronize, Move misplaced files, Resynchronize and Remove stale copies on Secondary. Buttons: Apply, Done, Defaults and Move Now, Pause or Resume while a run moves files, and Stop during a Mover Tuning run. |
| **Help** | Debug package (.zip), a link to the support thread, GitHub link and a collapsible "CLI help commands" panel. |

Per-share overrides are on each share's own page (Shares → click a share → Mover Tuning).

> **Tip:** click on any option or press **F1** on the settings page to read a detailed description of all settings.

## Plugin Settings

![Plugin Settings](screenshots/settings.png)

<details>
<summary>More screenshots</summary>

### Filters

![Filters](screenshots/filters.png)

### Options

![Options](screenshots/options.png)

### Help

![Help](screenshots/help.png)

</details>

## Usage

After installation, Test Mode is disabled by default. Enable Test Mode before reviewing `/tmp/ca.mover.tuning/Mover_actions_date.list` to confirm that the mover will move/keep/sync files as expected. In Test Mode, the notice at the end of the run gives only how much would move or sync: what is in the way on Primary or Secondary shows only in the log, when logging is on.

Commands that can be launched from a terminal or a script (`age_mover` is installed on your path; the full path is `/usr/local/emhttp/plugins/ca.mover.tuning/age_mover`):

| Command | What it does |
| --- | --- |
| `age_mover start` | Starts the age_mover with the settings you set in the GUI. |
| `age_mover stop` | Forced stop of the age_mover process tree. Not recommended: it can leave partial files and incomplete hardlink transfers. Use `softstop` instead. It also stops a forced move, Move Now without the filters or a share's Move at any step, its before script included: no move starts after that, and once the before script has had its turn, an after script that has not started yet still runs. If Unraid's move has a file in hand, that file is finished first. |
| `age_mover softstop` | Soft stop (recommended) of a Mover Tuning run. Cleanly exits the loops (Filtering, Deciding, Moving); an ongoing file transfer is not interrupted, and the stop occurs after the current file operation. Turbo write is restored afterwards. Also works on Unraid before 7.2.1. Before the move of a forced move, Move Now without the filters or a share's Move starts, as during its before script, it keeps that move from starting; the after script still runs. |
| `age_mover pause` | Pauses a run that is moving files, like the Pause button: an Rsync copy waits at once, a Move copy once its file is done. |
| `age_mover resume` | Resumes a paused run. The next scheduled run or a cache watchdog trigger also resumes it. |
| `age_mover status` | Checks if age_mover is running (also on Unraid before 7.2.1), or a forced move, Move Now without the filters or a share's Move, from its first step to the end of its after script. |
| `age_mover reset` | Resets the plugin config and schedules to default values and deletes the override config folder. |
| `age_mover restorecopies` | Puts synchronized files that are missing from their shares, as after a pool is lost, back from their copies: see [Restore](#restore). |
| `age_mover debug` | Creates a diagnostics ZIP at `/boot/logs/ca.mover.tuning-debug-<date-time>.zip`. |
| `age_mover watchdog` | Starts a run when a cache:yes share's primary pool reaches the Cache watchdog trigger level. Run by cron, so you normally don't need to call it yourself. |
| `age_mover --help` | Shows the usage for your version. |

On Unraid older than 7.2.1 you can use `mover` instead of `age_mover` (for example `mover start`). On 7.2.1+ `mover` runs the built-in Unraid mover, so use `age_mover`.

See the [Mover Tuning thread on the Unraid support forum](https://forums.unraid.net/topic/70783-plugin-mover-tuning/) for more details and discussions. When asking for help, attach the debug package from the Help section.

## License

Released under the [GPL-2.0 license](LICENSE).

## Thanks

This was originally created by [Squid](https://github.com/Squidly271).

@2023 – Updated by [hugenbd](https://github.com/hugenbd/ca.mover.tuning), with contributions by [Castcore](https://github.com/Castcore), [Swarles](https://github.com/hugenbd/ca.mover.tuning/commit/64e06e91bd83431d768346e4d8158f7be039564e), [Dphelan](https://github.com/dphelan) and [Davendsai](https://github.com/davendesai).

@2024 – Updated by [R3yn4ld](https://github.com/R3yn4ld/ca.mover.tuning).

@2025 – Updated by [masterwishx](https://github.com/masterwishx/ca.mover.tuning).

@2026 – Updated by [masterwishx](https://github.com/masterwishx/ca.mover.tuning) and [chodeus](https://github.com/chodeus), with contributions by [2026 commit contributors](https://github.com/masterwishx/ca.mover.tuning/graphs/contributors?from=2026-01-01&to=2026-12-31).

### All contributors

<!-- markdownlint-disable MD033 -->
<a href="https://github.com/masterwishx/ca.mover.tuning/graphs/contributors">
  <img src="https://contrib.rocks/image?repo=masterwishx/ca.mover.tuning&columns=15" width="600" alt="All contributors" />
</a>
<!-- markdownlint-enable MD033 -->
