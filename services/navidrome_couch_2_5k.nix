{
  config,
  inputs,
  ...
}:
let
  endpoint = config.services.endpoints.navidrome-couch-2-5k;
in
{
  imports = [
    inputs.navidrome-couch-2-5k.nixosModules.default
  ];

  services.endpoints.navidrome-couch-2-5k.nginx.proxy = true;

  services.navidrome-couch-2-5k = {
    enable = true;
    listenAddress = "127.0.0.1";
    port = endpoint.tcp.http;
    environmentFile = "/etc/nixos/secrets/navidrome-couch-2-5k.env";
  };

  # The app has no login and uses a shared Navidrome account.
  services.nginx.virtualHosts.${endpoint.hostnames.public}.locations."/".extraConfig = ''
    allow 100.64.0.0/10;
    allow fd7a:115c:a1e0::/48;
    deny all;
  '';

  services.applicationBackups.navidrome-couch-2-5k = {
    paths = [ "/var/lib/private/navidrome-couch-2-5k" ];
  };
}
