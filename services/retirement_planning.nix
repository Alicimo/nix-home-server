{ config, pkgs, ... }:
let
  port = config.services.endpoints.retirement-planning.tcp.http;
  appDir = "/home/alistair/workspace/retirement_planning";
  dataDir = "${config.services.globalVars.appDataDir}/retirement-planning";
in
{
  services.endpoints.retirement-planning.nginx = {
    proxy = true;
    proxyWebsockets = true;
  };

  systemd.services.retirement-planning = {
    description = "Retirement Planning FastAPI app";
    wantedBy = [ "multi-user.target" ];
    after = [ "network-online.target" ];
    wants = [ "network-online.target" ];
    unitConfig.RequiresMountsFor = [ dataDir ];

    environment = {
      LD_LIBRARY_PATH = "${pkgs.stdenv.cc.cc.lib}/lib";
      RETIREMENT_DATA_DIR = dataDir;
      UV_PYTHON_DOWNLOADS = "never";
    };

    serviceConfig = {
      User = "alistair";
      WorkingDirectory = appDir;
      ExecStartPre = [
        "${pkgs.coreutils}/bin/test -f ${dataDir}/settings.json"
        "${pkgs.uv}/bin/uv sync --frozen --no-dev --no-install-project --python ${pkgs.python313}/bin/python"
      ];
      ExecStart = "${appDir}/.venv/bin/python -m uvicorn retirement_planning.main:app --host 127.0.0.1 --port ${toString port} --reload";
      Restart = "on-failure";
      RestartSec = "5s";
    };
  };

  services.applicationBackups.retirement-planning = {
    group = "documents";
    paths = [ dataDir ];
    exclude = [
      "${dataDir}/.dashboard-cache.json"
      "${dataDir}/.fx-cache.csv"
    ];
  };
}
