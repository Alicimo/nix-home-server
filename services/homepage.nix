{ config, lib, ... }:
let
  endpoint = config.services.endpoints.homepage;
  webEndpoints = lib.filter (entry: entry.name != "homepage") config.services.webEndpoints;
in
{
  services.endpoints.homepage.nginx = {
    proxy = true;
  };

  services.homepage-dashboard = {
    enable = true;
    listenPort = endpoint.tcp.http;
    allowedHosts = endpoint.hostnames.public;
    openFirewall = false;
    customCSS = ''
      /* Keep resource groups and their labels aligned on narrow screens. */
      @media (max-width: 639px) {
        #widgets-wrap > .widget-container:has(.information-widget-resource) {
          width: 100%;
          margin-bottom: 0.75rem;
        }

        #widgets-wrap > .widget-container:has(.information-widget-resource) > div:first-child {
          display: grid;
          grid-template-columns: repeat(auto-fit, minmax(140px, 1fr));
          gap: 0 0.75rem;
          width: 100%;
        }

        #widgets-wrap .information-widget-resource {
          margin-right: 0;
          min-width: 0;
        }

        #widgets-wrap > .widget-container:has(.information-widget-resource) > div:last-child {
          margin-left: 0;
          text-align: left;
        }
      }
    '';
    settings = {
      title = config.networking.hostName;
      layout.Services = {
        style = "row";
        columns = 4;
      };
    };
    services = [
      {
        Services = map (entry: {
          ${entry.name} = {
            href = entry.url;
          }
          // lib.optionalAttrs (entry.icon != "") {
            inherit (entry) icon;
          };
        }) webEndpoints;
      }
    ];
    widgets = [
      {
        resources = {
          label = config.networking.hostName;
          cpu = true;
          memory = true;
          cputemp = true;
          uptime = true;
        };
      }
      {
        resources = {
          label = "Storage";
          disk = [
            "/"
            config.services.globalVars.dataDir
          ];
          expanded = true;
        };
      }
    ];
  };

  systemd.services.homepage-dashboard.environment.HOSTNAME = "127.0.0.1";

  services.nginx.virtualHosts.${endpoint.hostnames.public}.locations."/".extraConfig = ''
    allow 100.64.0.0/10;
    allow fd7a:115c:a1e0::/48;
    deny all;
  '';
}
