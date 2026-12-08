{ config, lib, ... }:
{
  services.endpoints.paperless.nginx = {
    proxy = true;
  };

  services.paperless = {
    enable = true;
    port = config.services.endpoints.paperless.tcp.http;
    dataDir = "${config.services.globalVars.dataDir}/paperless";
    passwordFile = "/etc/nixos/secrets/paperless-password";
    consumptionDirIsPublic = true;
    settings = {
      PAPERLESS_OCR_LANGUAGE = "deu+eng";
      PAPERLESS_AUTO_LOGIN_USERNAME = "admin";
    };
  };

  services.applicationBackups.paperless = {
    group = "documents";
    paths = [
      config.services.paperless.dataDir
    ]
    ++
      lib.filter
        (
          path:
          path != config.services.paperless.dataDir
          && !(lib.hasPrefix "${config.services.paperless.dataDir}/" path)
        )
        [
          config.services.paperless.mediaDir
          config.services.paperless.consumptionDir
        ];
    exclude = [
      "${config.services.paperless.dataDir}/index"
      "${config.services.paperless.dataDir}/log"
    ];
  };
}
