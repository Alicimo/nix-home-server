# Nextcloud retirement

Completed on 2026-12-08. Nextcloud is disabled, its web endpoint and application
units are removed, and `/var/lib/nextcloud` is gone. Shared services remain healthy.

## Retained data

Standalone exports are in the private, user-owned directory:

`/mnt/data/documents/Nextcloud-retirement-2026-12-07/`

- `exports/contacts-master.vcf`: 185 contacts with 185 distinct UIDs. Current UID
  precedence retained 74 current cards and 111 historical-only cards, superseding
  41 historical versions. The current contacts were migrated to iCloud;
  historical-only contacts were not automatically imported.
- `exports/bookmarks.json`: three distinct bookmark datasets, including folders,
  tags, and provenance.
- `recovered-metadata/`: historical configuration/key material and six preserved
  workspace versions. Other small supporting files are in `supporting-metadata/`.
  Keep these files private; some contain old configuration secrets.
- `relocation-manifest.json`: source/destination paths and checksums for all
  52 relocated files.
- `final-retirement.json`: completion status, source accounting, and verified
  backup snapshot IDs. It reports `state = "complete"`, `removed_source = true`,
  and no errors.

Media is centralised in:

`/mnt/data/media/Photos/Nextcloud-retirement-2026-12-07/`

- `variants/` and `unmatched-images/`: the first 227 recovered files.
- `remaining-history/versions/`: 9,431 historical version files.
- `remaining-history/deleted-review/`: 113 previously deleted entries.
- The manifests retain original paths, checksums, and references to exact copies
  already in the main photo library. Version/deletion timestamps are included in
  filenames while ordinary media extensions are preserved.

There are 9,771 exported media files. The later export added 40.02 GiB, including
higher-resolution videos and potentially incomplete files. Duplicate/quality
pruning was deliberately deferred; deleted entries are labeled for review.

## Removed data and configuration

The four obsolete archive directories were removed after complete accounting:

- `/mnt/data/nextcloud_backup`
- `/mnt/data/containers/nextcloud`
- `/mnt/data/containers/nextcloud_archive`
- `/mnt/data/containers/nextcloud_archive_var`

They contained 88.07 GiB of apparent file data. Final removal of
`/var/lib/nextcloud` removed another 73.32 GiB after preservation checks passed.
Physical free-space deltas were not measured. No additional full local backup
was created. Generated previews/application caches and the 893 research `.xmi`
annotation files were discarded; the latter was explicitly approved by the user.
All 893 original research text files were verified in the existing workspace
backup and its B2/Pi documents snapshots.

`services.toml` retains the disabled Nextcloud choice and its module, following
the repository registry convention. `services/restic.nix` excludes the removed
Nextcloud source from core backups. Core still protects Home Assistant,
Vaultwarden, and `/etc/nixos/secrets`. Documents and Photos remain protected by
the normal B2/Pi jobs. Existing historical snapshots continue normal retention;
no separate manual prune was issued.

## Verification and recovery

Configuration evaluation and full builds passed for the disable and backup-source
changes. Final documents/photo jobs on both B2 and the Pi succeeded. Each passed
three streamed recovery/checksum checks. Both documents snapshots contained the
53 preservation paths; both photo snapshots contained the 21,812 relevant media
and manifest paths, including existing exact library copies. All 52 relocated
files were independently rehashed successfully, and the master VCF was parsed
again. The final snapshot IDs are recorded in `final-retirement.json`.

The original application's raw database is no longer retained locally. Restoring
Nextcloud would require a compatible pre-retirement core snapshot, restored into
private staging and checked for version/permissions before re-enabling the module.
Historical core snapshot IDs are recorded in `exports/cleanup-report.json`.
Re-enabling the service alone would not restore the removed data. Prefer the
standalone VCF/bookmark exports for migration to other services.

On iOS, CalDAV was removed and the current contacts migrated to iCloud. The old
Nextcloud contact account and app should be removed after checking app-local files.

The one-off migration scripts, temporary diagnostics, and temporary Python runtime
pin were removed after completion. The existing `scripts/mount-restic-backups`
utility remains. Unrelated worktree edits were preserved.
