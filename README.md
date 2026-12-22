# tiefenbacher

Personal NixOS server configuration with a TOML-driven service registry.

## Service registry

[`services.toml`](services.toml) is the central inventory of applications.

```toml
[navidrome]
module = "services/navidrome.nix"
subdomain = "music"
http_port = 4533
icon = "navidrome.png"
```

The registry selects which NixOS modules to import and checks for hostname
and port conflicts. For services with a subdomain, it also generates nginx
virtual hosts with TLS, Homepage entries and Gatus uptime checks.

Services are enabled by default. Set `enabled = false` to skip a module and
its backup declaration while keeping its configuration and data intact.

Application configuration and proxy behavior live in [`services/`](services/).
Each service that needs backups declares its own paths and exclusions through
[`services.applicationBackups`](modules/application-backups.nix). The shared
[Restic configuration](services/restic.nix) handles destinations, scheduling
and retention.

## Under the hood

- [`service-registry.nix`](service-registry.nix) — inventory validation and module selection
- [`service-endpoints.nix`](service-endpoints.nix) — endpoint assignments, collision detection and service discovery
- [`recovery-kit/`](recovery-kit/) — encrypted disaster recovery kit
- [`docs/backups.md`](docs/backups.md) — backup strategy and restore procedures
