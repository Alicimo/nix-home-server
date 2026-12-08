# Family files

FileBrowser Quantum serves the data drive at `https://files.alistair-martin.com`.
The `filebrowser` entry in `services.toml` controls its hostname, port and inclusion
in the system, Homepage and monitoring. The backend listens only on localhost;
nginx provides HTTPS and supports large uploads and WebSockets.

## First login

Ensure `files.alistair-martin.com` resolves to the same server as your other
services (an existing wildcard DNS record also works). Nginx obtains the
certificate through the shared ACME configuration. Build and activate:

```sh
nix flake check --no-build
nix build .#nixosConfigurations.tiefenbacher.config.system.build.toplevel
sudo nixos-rebuild switch --flake .#tiefenbacher
```

After building and activating the configuration, retrieve the generated initial
password locally:

```sh
sudo journalctl -u filebrowser-quantum.service -b --grep='Generated initial admin password'
```

Log in as `admin` and set a new password when prompted. Quantum generates this
password only when creating the initial database; subsequent restarts preserve
accounts and passwords. No password is stored in the Nix configuration.

Create a separate non-admin account for each family member in the admin UI.
Password signup is disabled. New accounts can browse, download, upload, rename,
move and delete shared files. Deletion requires confirmation; public sharing and
administrator permissions are off by default. These are shared files: changes
also appear through Samba. Configure narrower source scopes in the admin UI for
any account that should only see a subfolder.

On iPhone or iPad, open the URL in Safari and use **Share → Add to Home Screen**
for convenient access. After activation, verify photo upload, document download
and opening a file in another app on a family device. This is a web app, not an
automatic background photo backup service.

## Storage and permissions

The source is the entire `services.globalVars.dataDir` (`/mnt/data`), matching
Samba, including application state and backup folders. New family accounts
receive access to the whole source unless their scope is narrowed in the admin
UI. Symbolic links are excluded to avoid following links outside the shared
drive.

The process runs as `alistair:users`, matching Samba's forced owner/group, and
creates files/directories with modes 0644/0755. It does not recursively change
existing ownership or permissions. Files owned by another application may still
be read-only. The service waits for the data drive's mount and cannot access
home directories or `/etc/nixos/secrets`.

Accounts, shares and settings persist in
`/var/lib/filebrowser-quantum/filebrowser.sqlite`; generated previews and indexes
use `/var/cache/filebrowser-quantum`. The state directory is selected for both
core Restic jobs; caches are not. As with other live application selections,
this is a file backup, not a transactionally consistent database export. Stop
the service before restoring its state and preserve SQLite WAL files. Shared
files retain their existing backup coverage: exposing a folder does not add it
to Restic.

To disable the service, set `enabled = false` in its registry entry. Its files
and account database are retained.
