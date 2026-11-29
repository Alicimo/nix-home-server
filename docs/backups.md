# Restic backups

`services/restic.nix` shares paths, exclusions, and retention between B2 and the
Pi-hole USB repositories at `/mnt/usb/backups/tiefenbacher/{core,documents,photos}`.
All groups keep 14 daily, 8 weekly, 12 monthly, and 10 yearly snapshots.
B2 jobs run at 01:15, 02:15, and 03:15 without randomized delays. Local jobs run
daily at 06:00, 07:00, and 08:00
respectively; they have independent timers and can overlap if a job takes over
an hour. Each backup applies retention and checks repository metadata. Native
check-only jobs read a random 5% of each local repository on Sundays at noon.
All timers catch up after downtime.

Local jobs use standard SFTP through the `restic-pihole` SSH host entry,
configured with the existing `/home/alistair/.ssh/id_ed25519` and `known_hosts`.
Automatic initialization is disabled for local repositories: a missing USB disk
or repository causes a backup failure. The underlying `/mnt/usb` directory must
remain root-owned and non-writable by `alistair`. To provision a replacement disk,
mount it first and explicitly initialize the repositories with
`sudo restic-core-pihole init` (and the documents/photos equivalents).

NixOS provides the service units and command wrappers; replace `core` below with
`documents` or `photos` as needed:

```sh
sudo systemctl start restic-backups-core-pihole.service
systemctl list-timers '*pihole*'
sudo journalctl -u restic-backups-core-pihole.service -n 30
sudo restic-core-pihole snapshots
sudo restic-core-pihole restore latest --target /var/tmp/private-restore
sudo restic-core-pihole check --read-data-subset=5%
ssh pihole 'df -h /mnt/usb'
```

Create restore destinations with mode 0700. Both targets use
`/etc/nixos/secrets/restic-password`; keep an independent recovery copy of that
password. The Pi-hole stores encrypted data without the password. B2 recovery
also requires `/etc/nixos/secrets/restic-b2.env`. Preserve the original password
when restoring existing repositories. Existing live-application backup behavior
is unchanged.
