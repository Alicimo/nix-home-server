{
  config,
  lib,
  ...
}:
let
  bucket = "tiefenbacher-restic";
  passwordFile = "/etc/nixos/secrets/restic-password";
  environmentFile = "/etc/nixos/secrets/restic-b2.env";
  backupUser = config.users.users.alistair;
  dataDir = config.services.globalVars.dataDir;
  applications = builtins.attrValues config.services.applicationBackups;
  groups =
    lib.mapAttrs
      (name: paths: {
        paths = lib.unique (
          paths ++ lib.concatMap (app: app.paths) (lib.filter (app: app.group == name) applications)
        );
        exclude = lib.unique (
          lib.concatMap (app: app.exclude) (lib.filter (app: app.group == name) applications)
        );
      })
      {
        core = [ "/etc/nixos/secrets" ];
        documents = [
          "${dataDir}/documents"
          "${dataDir}/backups"
        ];
        photos = [ "${config.services.globalVars.mediaDir}/Photos" ];
      };
  backups = lib.mapAttrs (
    name: group:
    group
    // {
      initialize = true;
      inhibitsSleep = true;
      runCheck = true;
      repository = "b2:${bucket}:${name}";
      inherit passwordFile environmentFile;
      pruneOpts = [
        "--keep-daily 14"
        "--keep-weekly 8"
        "--keep-monthly 12"
        "--keep-yearly 10"
      ];
      timerConfig = {
        OnCalendar =
          {
            core = "01:15";
            documents = "02:15";
            photos = "03:15";
          }
          .${name};
        Persistent = true;
      };
    }
  ) groups;
  localBackups = lib.mapAttrs' (
    name: backup:
    lib.nameValuePair "${name}-pihole" (
      backup
      // {
        repository = "sftp:restic-pihole:/mnt/usb/backups/tiefenbacher/${name}";
        environmentFile = null;
        initialize = false;
        timerConfig = {
          OnCalendar =
            {
              core = "06:00";
              documents = "07:00";
              photos = "08:00";
            }
            .${name};
          Persistent = true;
        };
      }
    )
  ) backups;
in
{
  imports = [ ../modules/application-backups.nix ];

  systemd.services = lib.mapAttrs' (
    name: _:
    lib.nameValuePair "restic-backups-${name}" {
      unitConfig.RequiresMountsFor = [ dataDir ];
    }
  ) (backups // localBackups);

  programs.ssh.extraConfig = ''
    Host restic-pihole
      HostName pihole
      User ${backupUser.name}
      IdentityFile ${backupUser.home}/.ssh/id_ed25519
      IdentitiesOnly yes
      BatchMode yes
      StrictHostKeyChecking yes
      UserKnownHostsFile ${backupUser.home}/.ssh/known_hosts
      ConnectTimeout 15
      ServerAliveInterval 30
      ServerAliveCountMax 3
  '';

  services.restic.backups =
    backups
    // localBackups
    // lib.mapAttrs' (
      name: backup:
      lib.nameValuePair "${name}-check" (
        backup
        // {
          paths = [ ];
          pruneOpts = [ ];
          initialize = false;
          checkOpts = [ "--read-data-subset=5%" ];
          timerConfig = {
            OnCalendar = "Sun *-*-* 12:00:00";
            Persistent = true;
          };
        }
      )
    ) localBackups;
}
