{ config, ... }:
let
  mediaDir = "${config.services.globalVars.mediaDir}/YouTube";
  port = config.services.endpoints.pinchflat.tcp.http;
in
{
  services.endpoints.pinchflat.nginx = {
    proxy = true;
    proxyWebsockets = true;
  };

  services.pinchflat = {
    enable = true;
    port = port;
    mediaDir = mediaDir;
    openFirewall = false;
    selfhosted = true;
  };

  services.applicationBackups.pinchflat = {
    paths = [ "/var/lib/pinchflat" ];
    exclude = [
      "/var/lib/pinchflat/tmp"
      "/var/lib/pinchflat/logs"
    ];
  };
}
