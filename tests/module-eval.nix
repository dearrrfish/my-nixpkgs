{
  inputs,
  pkgs,
  system,
}:
let
  inherit (pkgs) lib;
  standalonePkgs = import inputs.nixpkgs { inherit system; };
  mkHome =
    extraModules:
    inputs.home-manager.lib.homeManagerConfiguration {
      pkgs = standalonePkgs;
      modules = [
        inputs.self.homeManagerModules.default
        {
          home.username = "module-test";
          home.homeDirectory =
            if system == "aarch64-darwin" then "/Users/module-test" else "/home/module-test";
          home.stateVersion = "26.05";
        }
      ]
      ++ extraModules;
    };
  home = mkHome [ ];
  askhumanHome = mkHome [
    inputs.self.homeManagerModules.askhumanDarwin
    { programs.askhumanDarwin.enable = true; }
  ];
  evaluates = configuration: (builtins.tryEval configuration.activationPackage.drvPath).success;
  nixos = inputs.nixpkgs.lib.nixosSystem {
    system = "x86_64-linux";
    modules = [
      inputs.self.nixosModules.default
      {
        networking.hostName = "module-test";
        system.stateVersion = "26.05";
        boot.loader.grub.enable = false;
        fileSystems."/" = {
          device = "/dev/disk/by-label/root";
          fsType = "ext4";
        };
      }
    ];
  };
  expectedPackages = lib.sort (a: b: a < b) (
    [
      "cl/cli-proxy-api"
      "de/deepseek-harness"
      "do/doubao-murmur"
      "ds/dsh-TUI-git"
      "ds/dsh-desktop"
      "ds/dsh-desktop-beta"
      "ds/dsh-desktop-next"
      "ds/dsh-tui"
      "es/escrcpy"
      "fc/fcitx5-vocotype"
      "fr/freecontrol2"
    ]
    # The Darwin-only release binary; Linux keeps using the upstream flake.
    ++ lib.optional (system == "aarch64-darwin") "as/askhuman"
  );
  overlayPkgs = import inputs.nixpkgs {
    inherit system;
    overlays = [ inputs.self.overlays.default ];
  };
  results = {
    homeManagerAggregation = evaluates home;
    askhumanHomeManager =
      if system == "aarch64-darwin" then
        evaluates askhumanHome
        && builtins.elem inputs.self.packages.${system}."as/askhuman" askhumanHome.config.home.packages
      else
        !evaluates askhumanHome;
    retiredPackageAbsent =
      !(inputs.self.packages.${system} ? "as/askhuman-my")
      && !(inputs.self.packages.${system} ? "ma/magpie")
      && (system == "aarch64-darwin" || !(inputs.self.packages.${system} ? "as/askhuman"));
    standalonePkgsHasNoConsumerOverlay = !(standalonePkgs ? local);
    nixosAggregation =
      nixos.config.networking.hostName == "module-test"
      && builtins.isString nixos.config.system.build.toplevel.drvPath;
    packageNames = builtins.attrNames inputs.self.packages.${system} == expectedPackages;
    overlayNames = builtins.attrNames overlayPkgs.local == expectedPackages;
  };
  failures = builtins.attrNames (lib.filterAttrs (_: passed: !passed) results);
in
assert lib.assertMsg (
  failures == [ ]
) "Module evaluation failed: ${lib.concatStringsSep ", " failures}";
pkgs.runCommand "module-eval"
  {
    evidence = builtins.toJSON {
      inherit system results;
      homeManagerActivation = builtins.unsafeDiscardStringContext home.activationPackage.drvPath;
      nixosSystem = builtins.unsafeDiscardStringContext nixos.config.system.build.toplevel.drvPath;
    };
  }
  ''
    mkdir -p "$out"
    printf '%s\n' "$evidence" > "$out/results.json"
  ''
