# Recovery kit

## Build

From the repository root:

```sh
sudo python3 recover.pyy-kit/build.py
```

Prompts twice for the GPG passphrase. An optional output-directory argument
overrides the dated default under `/var/tmp`. Existing outputs and paths inside
this checkout are refused.

Reads `/etc/nixos/secrets/restic-password` and
`/etc/nixos/secrets/restic-b2-recovery.env` (read-only B2 key; literal
`B2_ACCOUNT_ID=...` and `B2_ACCOUNT_KEY=...` assignments).

Produces `START-HERE.txt`, `recovery-kit.tar.gpg`, and `SHA256SUMS`. The encrypted
archive contains credentials, recovery scripts/docs, and tracked configuration
files plus flake.lock. Untracked configuration files are excluded.

## Recover

Follow the generated `START-HERE.txt` to decrypt, then run these commands from
`recovery-kit-private/`:

```sh
python3 recover.py                                      # List all three repositories
python3 recover.py restore /new/restore-dir --dry-run    # Preview files and sizes
sudo python3 recover.py restore /new/restore-dir         # Restore all three
sudo python3 recover.py restore /new/core-dir --only core --snapshot SNAPSHOT_ID
```

Defaults to each repository's latest snapshot, restoring into `core/`,
`documents/`, and `photos/` beneath a new destination. `ls` lists snapshot files.
Dry run reads metadata without creating directories or restoring files; it does
not verify all backup data. Failed restores retain partial files and return a
nonzero status. See `RUNBOOK.html` for application recovery.
