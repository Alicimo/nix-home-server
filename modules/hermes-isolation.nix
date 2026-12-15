{ config, pkgs, ... }:
let
  # Keep the UID stable because the outbound firewall matches socket owners.
  uid = 981;
  stateDir = "${config.services.globalVars.appDataDir}/hermes";
  workspace = "${stateDir}/workspace";

  nft = "${pkgs.nftables}/bin/nft";
  outboundRules = pkgs.writeText "hermes-outbound.nft" ''
    destroy table inet hermes_outbound
    table inet hermes_outbound {
      chain output {
        type filter hook output priority filter; policy accept;
        meta skuid ${toString uid} jump hermes
      }

      chain hermes {
        # Permit replies to inbound requests such as the local nginx proxy.
        ct direction reply ct state established accept

        # The resolvers currently configured on tiefenbacher.
        ip daddr 192.168.178.31 meta l4proto { tcp, udp } th dport 53 accept
        ip6 daddr 2a02:838a:2079:9000::1 meta l4proto { tcp, udp } th dport 53 accept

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

  probe = pkgs.writeShellApplication {
    name = "hermes-isolation-probe";
    runtimeInputs = with pkgs; [
      coreutils
      curl
      git
      gnugrep
    ];
    text = ''
      fail() {
        printf 'FAIL: %s\n' "$*" >&2
        exit 1
      }

      [[ $(id -un) == hermes && $(id -gn) == hermes ]] || fail "wrong user or group"
      [[ $(id -Gn) == hermes ]] || fail "unexpected supplementary groups"
      [[ $(umask) == 0077 ]] || fail "unexpected umask"
      [[ $PWD == "${workspace}" ]] || fail "wrong working directory"
      for dir in "${stateDir}" "${workspace}"; do
        [[ $(stat -c '%U:%G %a' "$dir") == 'hermes:hermes 700' ]] ||
          fail "expected hermes:hermes and mode 0700 on $dir"
      done

      scratch=$(mktemp -d .isolation-probe.XXXXXXXX)
      scratch=$(realpath "$scratch")
      trap 'rm -rf -- "$scratch"' EXIT
      git init --quiet --bare "$scratch/source.git"
      git clone --quiet "$scratch/source.git" "$scratch/checkout"
      [[ -d "$scratch/checkout/.git" ]] || fail "local checkout missing"
      printf 'PASS: service identity, private workspace and local checkout\n'

      grep -Eq '^NoNewPrivs:[[:space:]]+1$' /proc/self/status ||
        fail "child process did not inherit NoNewPrivileges"
      printf 'PASS: child process inherits NoNewPrivileges\n'

      curl --fail --silent --show-error --max-time 20 https://example.com/ >/dev/null
      printf 'PASS: DNS and HTTPS\n'
    '';
  };
in
{
  users.groups.hermes = { };
  users.users.hermes = {
    isSystemUser = true;
    inherit uid;
    group = "hermes";
    home = stateDir;
    linger = false;
  };

  systemd.tmpfiles.rules = [
    "d ${stateDir} 0700 hermes hermes - -"
    "d ${workspace} 0700 hermes hermes - -"
  ];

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

  systemd.services.hermes-isolation-probe = {
    description = "Verify Hermes account and workspace permissions";
    unitConfig.RequiresMountsFor = [ stateDir ];
    requires = [ "hermes-outbound.service" ];
    after = [
      "hermes-outbound.service"
      "systemd-tmpfiles-setup.service"
    ];
    serviceConfig = {
      Type = "oneshot";
      ExecStart = "${probe}/bin/hermes-isolation-probe";
      User = "hermes";
      Group = "hermes";
      WorkingDirectory = workspace;
      UMask = "0077";
      NoNewPrivileges = true;
    };
  };
}
