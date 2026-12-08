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
  applications = builtins.attrValues config.services.applicationBackups;
  groups = {
    core = {
      paths = [
        "/var/lib/hass"
        "/var/lib/bitwarden_rs"
        "/etc/nixos/secrets"
      ];
    };

    documents = {
      paths = [
        "${config.services.globalVars.dataDir}/documents"
        "${config.services.globalVars.dataDir}/backups"
        "${config.services.paperless.dataDir}"
      ];
      exclude = [
        "${config.services.paperless.dataDir}/consume"
        "${config.services.paperless.dataDir}/index"
        "${config.services.paperless.dataDir}/log"
      ];
    };

    photos = {
      paths = [ "${config.services.globalVars.mediaDir}/Photos" ];
    };
  };
  selectedGroups = lib.mapAttrs (name: group: {
    paths = lib.unique (
      group.paths ++ lib.concatMap (app: app.paths) (lib.filter (app: app.group == name) applications)
    );
    exclude = lib.unique (
      (group.exclude or [ ])
      ++ lib.concatMap (app: app.exclude) (lib.filter (app: app.group == name) applications)
    );
  }) groups;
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
  ) selectedGroups;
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
