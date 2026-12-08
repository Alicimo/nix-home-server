{ config, ... }:
{
  services.endpoints.navidrome.nginx = {
    proxy = true;
  };

  services.navidrome = {
    enable = true;
    settings = {
      Address = "0.0.0.0";
      Port = config.services.endpoints.navidrome.tcp.http;
      MusicFolder = "${config.services.globalVars.mediaDir}/Music";
      DataFolder = "${config.services.globalVars.containerDir}/navidrome";
      EnableInsightsCollector = false;
    };
  };

  services.applicationBackups.navidrome = {
    paths = [ config.services.navidrome.settings.DataFolder ];
    exclude = [ "${config.services.navidrome.settings.DataFolder}/cache" ];
  };
}
