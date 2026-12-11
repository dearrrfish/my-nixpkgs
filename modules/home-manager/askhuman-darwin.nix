{ self }:
{
  config,
  lib,
  pkgs,
  ...
}:
let
  cfg = config.programs.askhumanDarwin;
  inherit (pkgs.stdenv.hostPlatform) system;
  supported = system == "aarch64-darwin";
in
{
  options.programs.askhumanDarwin.enable = lib.mkEnableOption "AskHuman on Apple Silicon";

  config = lib.mkIf cfg.enable {
    assertions = [
      {
        assertion = supported;
        message = "programs.askhumanDarwin requires aarch64-darwin. On Linux, use the upstream AskHuman Home Manager module.";
      }
    ];

    # AskHuman starts and updates its own job in the user's GUI launchd domain.
    home.packages = lib.optionals supported [ self.packages.${system}."as/askhuman" ];
  };
}
