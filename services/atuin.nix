{ config, ... }:
let
  dir = "${config.services.globalVars.appDataDir}/atuin/backup";
in
{
  services.atuin.enable = true;

  services.postgresqlBackup = {
    enable = true;
    databases = [ "atuin" ];
    location = dir;
    startAt = "00:15";
  };

  systemd.services.postgresqlBackup-atuin.unitConfig.RequiresMountsFor = [ dir ];

  services.applicationBackups.atuin = {
    paths = [ dir ];
    exclude = [ "${dir}/*.in-progress.sql*" ];
  };
}
