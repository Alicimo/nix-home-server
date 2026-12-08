{ config, ... }:
{
  services.endpoints.vaultwarden.nginx = {
    proxy = true;
  };

  services.vaultwarden = {
    enable = true;
    backupDir = "${config.services.globalVars.containerDir}/vaultwarden";
    config.ROCKET_PORT = config.services.endpoints.vaultwarden.tcp.http;
  };

  services.applicationBackups.vaultwarden = {
    paths = [ config.services.vaultwarden.backupDir ];
    exclude = [
      "${config.services.vaultwarden.backupDir}/icon_cache"
      "${config.services.vaultwarden.backupDir}/tmp"
    ];
  };
}
