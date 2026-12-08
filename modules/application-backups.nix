{ lib, ... }:
{
  options.services.applicationBackups = lib.mkOption {
    default = { };
    description = "Application-owned file selections for the shared Restic jobs.";
    type = lib.types.attrsOf (
      lib.types.submodule {
        options = {
          group = lib.mkOption {
            type = lib.types.enum [
              "core"
              "documents"
              "photos"
            ];
            default = "core";
          };
          paths = lib.mkOption {
            type = lib.types.listOf lib.types.str;
            default = [ ];
          };
          exclude = lib.mkOption {
            type = lib.types.listOf lib.types.str;
            default = [ ];
          };
        };
      }
    );
  };
}
