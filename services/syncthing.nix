{ config, ... }:
let
  dir = "${config.services.globalVars.dataDir}/backups/mirrors";
  endpoint = config.services.endpoints.syncthing;
in
{
  services.syncthing = {
    enable = true;
    guiAddress = "127.0.0.1:${toString endpoint.tcp.http}";
    dataDir = "/var/lib/syncthing";
    configDir = "/var/lib/syncthing";
    openDefaultPorts = true;

    # Enrol machines interactively without losing them on the next rebuild.
    overrideDevices = false;
    overrideFolders = false;
    settings = {
      gui.insecureSkipHostcheck = true;
      defaults.folder = {
        type = "receiveonly";
        ignorePerms = true;
        versioning.type = "";
      };
      options = {
        urAccepted = -1;
        crashReportingEnabled = false;
      };
    };
  };

  services.endpoints.syncthing = {
    nginx.proxy = true;
    tcp.sync = 22000;
    udp = {
      sync = 22000;
      discovery = 21027;
    };
  };

  services.nginx.virtualHosts.${endpoint.hostnames.public}.locations."/".extraConfig = ''
    allow 100.64.0.0/10;
    allow fd7a:115c:a1e0::/48;
    deny all;
  '';

  systemd.tmpfiles.rules = [
    "d ${dir} 2750 syncthing users - -"
  ];

  systemd.services.syncthing = {
    unitConfig.RequiresMountsFor = [ dir ];
    serviceConfig = {
      StateDirectory = "syncthing";
      StateDirectoryMode = "0700";
      UMask = "0027";
    };
  };

  services.applicationBackups.syncthing = {
    paths = [ config.services.syncthing.configDir ];
    exclude = [ "${config.services.syncthing.databaseDir}/index*" ];
  };
}
