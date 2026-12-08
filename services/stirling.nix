{ config, ... }:
let
  dir = "${config.services.globalVars.containerDir}/stirling";
  port = toString config.services.endpoints.stirling.tcp.http;
in
{
  services.endpoints.stirling.nginx = {
    proxy = true;
  };

  virtualisation.oci-containers.containers = {
    stirling = {
      image = "ghcr.io/stirling-tools/stirling-pdf:latest";
      pull = "always";
      volumes = [
        "${dir}/trainingData:/usr/share/tessdata" # Required for extra OCR languages
        "${dir}/extraConfigs:/configs"
      ];
      ports = [ "${port}:8080" ];
    };
  };

  services.applicationBackups.stirling = {
    paths = [ dir ];
  };
}
