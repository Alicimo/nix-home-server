{
  config,
  pkgs,
  lib,
  ...
}:
let
  endpoint = config.services.endpoints.filebrowser;
  dataDir = config.services.globalVars.dataDir;
  stateDir = "/var/lib/filebrowser-quantum";
  cacheDir = "/var/cache/filebrowser-quantum";
  configFile = (pkgs.formats.yaml { }).generate "filebrowser-quantum.yaml" {
    http = {
      listen = "127.0.0.1";
      port = endpoint.tcp.http;
      externalUrl = "https://${endpoint.hostnames.public}";
      trustProxyHeaders = true;
    };
    server = {
      disableUpdateCheck = true;
      database.path = "${stateDir}/filebrowser.sqlite";
      inherit cacheDir;
      sources = [
        {
          path = dataDir;
          name = "Family files";
          config = {
            defaultEnabled = true;
            defaultPermissions = {
              view = true;
              download = true;
              modify = true;
              delete = true;
              create = true;
              configured = true;
            };
            rules = [
              {
                folderPath = "/";
                ignoreSymlinks = true;
              }
            ];
          };
        }
      ];
    };
    auth.methods.password.minLength = 12;
    userDefaults.listing.deleteAfterArchive = false;
    integrations.media.ffmpegPath = "${pkgs.ffmpeg}/bin";
  };
in
{
  services.endpoints.filebrowser.nginx = {
    proxy = true;
    proxyWebsockets = true;
  };

  services.nginx.virtualHosts.${endpoint.hostnames.public} = {
    extraConfig = "client_max_body_size 0;";
    locations."/".extraConfig = ''
      proxy_request_buffering off;
      proxy_buffering off;
      proxy_read_timeout 3600s;
      proxy_send_timeout 3600s;
    '';
  };

  systemd.services.filebrowser-quantum = {
    description = "FileBrowser Quantum family file manager";
    wantedBy = [ "multi-user.target" ];
    after = [ "network.target" ];
    unitConfig.RequiresMountsFor = [ dataDir ];
    serviceConfig = {
      # Match Samba's forced ownership without changing existing drive permissions.
      User = "alistair";
      Group = "users";
      UMask = "0022";
      ExecStart = "${lib.getExe pkgs.filebrowser-quantum} -c ${configFile}";
      WorkingDirectory = stateDir;
      StateDirectory = "filebrowser-quantum";
      StateDirectoryMode = "0700";
      CacheDirectory = "filebrowser-quantum";
      CacheDirectoryMode = "0700";
      Restart = "on-failure";
      RestartSec = "5s";
      NoNewPrivileges = true;
      ProtectSystem = "strict";
      ProtectHome = true;
      PrivateTmp = true;
      ReadWritePaths = [ dataDir ];
      InaccessiblePaths = [ "-/etc/nixos/secrets" ];
    };
  };

  services.applicationBackups.filebrowser = {
    paths = [ stateDir ];
  };
}
