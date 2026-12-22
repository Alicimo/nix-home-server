{
  config,
  inputs,
  pkgs,
  ...
}:
let
  # Keep the UID stable because the outbound firewall matches socket owners.
  uid = 981;
  userManager = "user@${toString uid}.service";
  stateDir = "${config.services.globalVars.appDataDir}/hermes";
  hermesHome = "${stateDir}/.hermes";
  browserDir = "/var/lib/hermes-browser";
  cdpPort = "9222";
  cdpUrl = "http://127.0.0.1:${cdpPort}";
  endpoint = config.services.endpoints.hermes;
  fqdn = endpoint.hostnames.public;

  nft = "${pkgs.nftables}/bin/nft";
  outboundRules = pkgs.writeText "hermes-outbound.nft" ''
    destroy table inet hermes_outbound
    table inet hermes_outbound {
      chain output {
        type filter hook output priority filter; policy accept;
        # Chromium's DevTools listener has no client authentication.
        ip daddr 127.0.0.1 tcp dport ${cdpPort} meta skuid != ${toString uid} counter reject
        ip6 daddr ::1 tcp dport ${cdpPort} meta skuid != ${toString uid} counter reject
        meta skuid ${toString uid} jump hermes
      }

      chain hermes {
        # Permit replies to inbound requests such as the local nginx proxy.
        ct direction reply ct state established accept

        # The resolvers currently configured on tiefenbacher.
        ip daddr 192.168.178.31 meta l4proto { tcp, udp } th dport 53 accept
        ip6 daddr 2a02:838a:2079:9000::1 meta l4proto { tcp, udp } th dport 53 accept

        oifname "lo" ip daddr 127.0.0.1 tcp dport ${cdpPort} counter accept
        oifname "lo" ip daddr 127.0.0.1 tcp dport ${toString endpoint.tcp.http} counter accept
        fib daddr type local counter reject
        oifname { "lo", "tailscale0" } counter reject
        ip daddr { 0.0.0.0/8, 10.0.0.0/8, 100.64.0.0/10, 127.0.0.0/8, 169.254.0.0/16, 172.16.0.0/12, 192.168.0.0/16, 224.0.0.0/3 } counter reject

        meta nfproto ipv4 tcp dport { 80, 443 } accept
        # A global IPv6 address on the LAN is also on-link. Allow global
        # web destinations only when routed through a link-local router.
        ip6 daddr 2000::/3 rt ip6 nexthop fe80::/10 tcp dport { 80, 443 } accept
        counter reject
      }
    }
  '';

in
{
  imports = [ inputs.hermes.nixosModules.default ];

  users.groups.hermes = { };
  users.users.hermes = {
    isSystemUser = true;
    inherit uid;
    group = "hermes";
    home = stateDir;
    # Restart-safe cron workers need a user bus even without a login session.
    linger = true;
  };

  services.hermes-agent = {
    enable = true;
    createUser = false;
    inherit stateDir;
    environmentFiles = [ "/etc/nixos/secrets/hermes.env" ];
    settings = {
      browser.cdp_url = cdpUrl;
      model = {
        provider = "openai-codex";
        default = "gpt-6-sol";
      };
      cron.require_restart_safe_scope = true;
      dashboard.basic_auth.username = "alistair";
      webapp = {
        enabled = true;
        host = "127.0.0.1";
        port = endpoint.tcp.http;
        public_url = "https://${fqdn}";
      };
    };
  };

  # Install the CLI without exporting HERMES_HOME for other users.
  environment.systemPackages = [ config.services.hermes-agent.package ];

  systemd.services.hermes-agent = {
    requires = [
      "hermes-outbound.service"
      userManager
    ];
    wants = [ "hermes-browser.service" ];
    after = [
      "hermes-outbound.service"
      "hermes-browser.service"
      userManager
    ];
    unitConfig.RequiresMountsFor = [ stateDir ];
  };

  systemd.services.hermes-browser = {
    description = "Dedicated Chromium browser for Hermes";
    requires = [ "hermes-outbound.service" ];
    after = [ "hermes-outbound.service" ];
    environment.HOME = browserDir;
    serviceConfig = {
      User = "hermes";
      Group = "hermes";
      StateDirectory = "hermes-browser";
      StateDirectoryMode = "0700";
      UMask = "0077";
      NoNewPrivileges = true;
      PrivateTmp = true;
      ProtectSystem = "strict";
      ExecStart = "${pkgs.chromium}/bin/chromium --headless --no-first-run --user-data-dir=${browserDir}/profile --remote-debugging-address=127.0.0.1 --remote-debugging-port=${cdpPort} about:blank";
      ExecStartPost = "${pkgs.curl}/bin/curl --fail --silent --show-error --output /dev/null --retry 8 --retry-connrefused --retry-max-time 15 --max-time 2 ${cdpUrl}/json/version";
      Restart = "always";
      RestartSec = 5;
    };
  };

  # Manage only our table so Docker and Tailscale keep their own rules.
  systemd.services.hermes-outbound = {
    description = "Limit outbound network access for the Hermes account";
    wantedBy = [ "multi-user.target" ];
    wants = [ "network-pre.target" ];
    before = [ "network-pre.target" ];
    reloadIfChanged = true;
    serviceConfig = {
      Type = "oneshot";
      RemainAfterExit = true;
      ExecStart = "${nft} --file ${outboundRules}";
      ExecReload = "${nft} --file ${outboundRules}";
      ExecStop = "${nft} destroy table inet hermes_outbound";
    };
  };

  services.endpoints.hermes.nginx = {
    proxy = true;
    proxyWebsockets = true;
  };

  services.nginx.virtualHosts.${fqdn} = {
    extraConfig = ''
      allow 100.64.0.0/10;
      allow fd7a:115c:a1e0::/48;
      deny all;
    '';
    locations."/".extraConfig = ''
      # Hermes does not send WebSocket keepalives on its loopback listener.
      proxy_read_timeout 3600s;
    '';
  };

  services.applicationBackups.hermes = {
    paths = [ stateDir ];
    exclude = [ "${hermesHome}/cache" ];
  };
}
