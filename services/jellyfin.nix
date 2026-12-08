{ config, ... }:
{
  services.endpoints.jellyfin.nginx = {
    proxy = true;
  };

  services.jellyfin.enable = true;

  services.applicationBackups.jellyfin = {
    paths = [ config.services.jellyfin.dataDir ];
    exclude = [
      "${config.services.jellyfin.dataDir}/log"
      "${config.services.jellyfin.dataDir}/transcodes"
    ];
  };
}
