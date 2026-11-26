{ config, ... }:
let
  port = toString config.services.endpoints.librespeed.tcp.http;
in {
  services.endpoints.librespeed.nginx = {
    proxy = true;
  };

  virtualisation.oci-containers.containers = {
    librespeed = {
      image = "lscr.io/linuxserver/librespeed";
      pull = "always";
      ports = ["${port}:80"];
      volumes = [
        "${config.services.globalVars.dataDir}/containers/librespeed/config:/config"
      ];
      environment = {
        PUID = "1000";
        PGID = "1000";
        TZ = "${config.time.timeZone}";
        PASSWORD = "PASSWORD";
      };
    };
  };
}
