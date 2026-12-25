{
  inputs,
  pkgs,
  system,
}:
let
  inherit (pkgs) lib;
  standalonePkgs = import inputs.nixpkgs { inherit system; };
  isDarwin = system == "aarch64-darwin";
  supportsDshGo = system == "x86_64-linux";

  mkHomeWith =
    modules:
    inputs.home-manager.lib.homeManagerConfiguration {
      pkgs = standalonePkgs;
      modules = [
        {
          home.username = "module-test";
          home.homeDirectory = if isDarwin then "/Users/module-test" else "/home/module-test";
          home.stateVersion = "26.05";
        }
      ]
      ++ modules;
    };
  mkHome = extraModules: mkHomeWith ([ inputs.self.homeManagerModules.default ] ++ extraModules);

  mkNixosWith =
    nixosSystem: modules:
    inputs.nixpkgs.lib.nixosSystem {
      system = nixosSystem;
      modules = [
        {
          networking.hostName = "module-test";
          system.stateVersion = "26.05";
          boot.loader.grub.enable = false;
          fileSystems."/" = {
            device = "/dev/disk/by-label/root";
            fsType = "ext4";
          };
        }
      ]
      ++ modules;
    };
  mkRelayNixos =
    nixosSystem: settings:
    mkNixosWith nixosSystem [
      inputs.self.nixosModules.dshGoRelay
      { services.dshGoRelay = settings; }
    ];

  evaluates = configuration: (builtins.tryEval configuration.activationPackage.drvPath).success;
  evaluatesNixos =
    configuration: (builtins.tryEval configuration.config.system.build.toplevel.drvPath).success;
  hasPackage = package: configuration: builtins.elem package configuration.config.home.packages;
  textOf = value: if builtins.isList value then lib.concatStringsSep " " value else toString value;
  mockPath = package: builtins.unsafeDiscardStringContext "${package}";
  hasAgentHostService =
    configuration:
    if isDarwin then
      (configuration.config.launchd.agents ? dsh-go-agent-host)
      && configuration.config.launchd.agents.dsh-go-agent-host.enable
    else
      configuration.config.systemd.user.services ? dsh-go-agent-host;

  # Mock packages prove that package overrides are wired through to the
  # installed package list and service commands without building the real ones.
  mockPackage =
    name: bin:
    standalonePkgs.runCommand "mock-${name}" { } ''
      mkdir -p "$out/bin"
      touch "$out/bin/${bin}"
      chmod +x "$out/bin/${bin}"
    '';
  mockDshGo = mockPackage "dsh-go" "dsh_go";
  mockRelay = mockPackage "dsh-go-relay" "dsh-go-relay";
  mockAgentHost = mockPackage "dsh-go-agent-host" "dsh-go-agents";

  guiPackage = inputs.self.packages.${system}."ds/dsh-go" or null;
  agentHostPackage = inputs.self.packages.${system}."ds/dsh-go-agent-host";

  home = mkHome [ ];
  askhumanHome = mkHome [
    inputs.self.homeManagerModules.askhumanDarwin
    { programs.askhumanDarwin.enable = true; }
  ];
  nixos = mkNixosWith "x86_64-linux" [ inputs.self.nixosModules.default ];

  # Enabled module fixtures.
  guiHome = mkHomeWith [
    inputs.self.homeManagerModules.dshGo
    { programs.dshGo.enable = true; }
  ];
  guiExtraEnvHome = mkHomeWith [
    inputs.self.homeManagerModules.dshGo
    {
      programs.dshGo.enable = true;
      programs.dshGo.extraEnv.DSH_GO_GATEWAY_HOST = "127.0.0.1";
    }
  ];
  guiOverrideHome = mkHomeWith [
    inputs.self.homeManagerModules.dshGo
    {
      programs.dshGo.enable = true;
      programs.dshGo.package = mockDshGo;
    }
  ];
  guiPrereleaseHome = mkHomeWith [
    inputs.self.homeManagerModules.dshGo
    {
      programs.dshGo.enable = true;
      programs.dshGo.package = inputs.self.packages.${system}."ds/dsh-go-prerelease" or mockDshGo;
    }
  ];
  guiStableCandidateHome = mkHomeWith [
    inputs.self.homeManagerModules.dshGo
    {
      programs.dshGo.enable = true;
      programs.dshGo.package = inputs.self.packages.${system}."ds/dsh-go-2.3.0" or mockDshGo;
    }
  ];
  guiCliHome = mkHome [
    {
      programs.dshGo.enable = true;
      programs.dshGoAgentHost.enable = true;
      programs.dshGoAgentHost.service.enable = false;
    }
  ];
  mutexHome = mkHome [
    {
      programs.dshGo.enable = true;
      programs.dshGoAgentHost.enable = true;
    }
  ];

  agentHostHome = mkHomeWith [
    inputs.self.homeManagerModules.dshGoAgentHost
    {
      programs.dshGoAgentHost.enable = true;
      programs.dshGoAgentHost.gatewayHost = "127.0.0.1";
      programs.dshGoAgentHost.extraPackages = [ standalonePkgs.openssh ];
      programs.dshGoAgentHost.extraEnv = {
        PATH = "/bad";
        DSH_GO_HOST_SUPERVISED = "0";
        DSH_GO_P2P = "0";
      };
    }
  ];
  agentHostOverrideHome = mkHomeWith [
    inputs.self.homeManagerModules.dshGoAgentHost
    {
      programs.dshGoAgentHost.enable = true;
      programs.dshGoAgentHost.package = mockAgentHost;
    }
  ];
  agentHostCliHome = mkHomeWith [
    inputs.self.homeManagerModules.dshGoAgentHost
    {
      programs.dshGoAgentHost.enable = true;
      programs.dshGoAgentHost.service.enable = false;
    }
  ];
  agentHostInvalidEnvHome = mkHomeWith [
    inputs.self.homeManagerModules.dshGoAgentHost
    {
      programs.dshGoAgentHost.enable = true;
      programs.dshGoAgentHost.extraEnv."BAD-NAME" = "x";
    }
  ];
  agentHostEnvironment =
    if evaluates agentHostHome then
      (
        if isDarwin then
          lib.concatStringsSep "\n" (
            lib.mapAttrsToList (
              name: value: "${name}=${value}"
            ) agentHostHome.config.launchd.agents.dsh-go-agent-host.config.EnvironmentVariables
          )
        else
          lib.concatStringsSep "\n" agentHostHome.config.systemd.user.services.dsh-go-agent-host.Service.Environment
      )
    else
      "";

  relayEnabledNixos = mkRelayNixos "x86_64-linux" {
    enable = true;
    host = "127.0.0.1";
    port = 8787;
    basePath = "/relay";
    heartbeatMs = 25000;
    maxStreamsPerHost = 64;
    maxTotalStreams = 1024;
    stunUrls = [ "stun:stun.example.com:3478" ];
    turnUrls = [ "turn:turn.example.com:3478?transport=udp" ];
    turnTtlSec = 3600;
    environmentFile = "/run/secrets/dsh-go-relay.env";
  };
  relayEnabledAarch64 = mkRelayNixos "aarch64-linux" {
    enable = true;
    basePath = "/relay";
    environmentFile = [
      "/run/secrets/dsh-go-relay.env"
      "/run/secrets/dsh-go-turn.env"
    ];
  };
  relayOverrideNixos = mkRelayNixos "x86_64-linux" {
    enable = true;
    package = mockRelay;
  };
  relayDefaultNixos = mkNixosWith "x86_64-linux" [
    inputs.self.nixosModules.default
    { services.dshGoRelay.enable = true; }
  ];
  relayInvalid = settings: mkRelayNixos "x86_64-linux" ({ enable = true; } // settings);
  relayService = relayEnabledNixos.config.systemd.services.dsh-go-relay;

  expectedPackages = lib.sort (a: b: a < b) (
    [
      "cl/cli-proxy-api"
      "de/deepseek-harness"
      "do/doubao-murmur"
      "ds/dsh-TUI-git"
      "ds/dsh-desktop"
      "ds/dsh-desktop-beta"
      "ds/dsh-desktop-next"
      "ds/dsh-go-agent-host"
      "ds/dsh-go-relay"
      "ds/dsh-tui"
      "es/escrcpy"
      "fc/fcitx5-vocotype"
      "fr/freecontrol2"
    ]
    # The desktop bundles are published for Linux x64 only.
    ++ lib.optional supportsDshGo "ds/dsh-go"
    ++ lib.optional supportsDshGo "ds/dsh-go-2.3.0"
    ++ lib.optional supportsDshGo "ds/dsh-go-prerelease"
    ++ lib.optional supportsDshGo "fl/flutter-sdk-3_47_7-archive"
    # The Darwin-only release binary; Linux keeps using the upstream flake.
    ++ lib.optional isDarwin "as/askhuman"
  );
  overlayPkgs = import inputs.nixpkgs {
    inherit system;
    overlays = [ inputs.self.overlays.default ];
  };
  results = {
    moduleExports =
      inputs.self.homeManagerModules ? dshGo
      && inputs.self.homeManagerModules ? dshGoAgentHost
      && inputs.self.nixosModules ? dshGoRelay;

    homeManagerAggregation = evaluates home;
    homeManagerDisabledDefaults =
      home.config.programs.dshGo.enable == false && home.config.programs.dshGoAgentHost.enable == false;
    askhumanHomeManager =
      if isDarwin then
        evaluates askhumanHome
        && builtins.elem inputs.self.packages.${system}."as/askhuman" askhumanHome.config.home.packages
      else
        !evaluates askhumanHome;
    retiredPackageAbsent =
      !(inputs.self.packages.${system} ? "as/askhuman-my")
      && !(inputs.self.packages.${system} ? "ma/magpie")
      && (isDarwin || !(inputs.self.packages.${system} ? "as/askhuman"));
    standalonePkgsHasNoConsumerOverlay = !(standalonePkgs ? local);
    nixosAggregation =
      nixos.config.networking.hostName == "module-test"
      && builtins.isString nixos.config.system.build.toplevel.drvPath;
    nixosDisabledDefaults = nixos.config.services.dshGoRelay.enable == false;

    # dsh-go: enabled and overridden on x86_64-linux, rejected elsewhere.
    dshGoEnabled = if supportsDshGo then evaluates guiHome && hasPackage guiPackage guiHome else true;
    dshGoDefaultVersion = !supportsDshGo || guiPackage.version == "2.3.0";
    dshGoUnsupportedPlatformRejected = supportsDshGo || !evaluates guiHome;
    dshGoPackageOverride =
      if supportsDshGo then evaluates guiOverrideHome && hasPackage mockDshGo guiOverrideHome else true;
    dshGoPrereleasePackageOverride =
      if supportsDshGo then
        evaluates guiPrereleaseHome
        && hasPackage inputs.self.packages.${system}."ds/dsh-go-prerelease" guiPrereleaseHome
      else
        true;
    dshGoStableCandidatePackageOverride =
      if supportsDshGo then
        evaluates guiStableCandidateHome
        && hasPackage inputs.self.packages.${system}."ds/dsh-go-2.3.0" guiStableCandidateHome
      else
        true;
    dshGoExtraEnv =
      !supportsDshGo
      || (
        evaluates guiExtraEnvHome
        && builtins.any (
          pkg: lib.hasInfix "dsh-go-extra-env" (pkg.name or "")
        ) guiExtraEnvHome.config.home.packages
      );

    # dsh-go-agent-host: enabled and overridden on Linux and Darwin.
    dshGoAgentHostEnabled = evaluates agentHostHome && hasPackage agentHostPackage agentHostHome;
    dshGoAgentHostService = evaluates agentHostHome && hasAgentHostService agentHostHome;
    dshGoAgentHostEnvironmentManaged =
      evaluates agentHostHome
      && lib.hasInfix "DSH_GO_HOST_SUPERVISED=" agentHostEnvironment
      && lib.hasInfix "PATH=" agentHostEnvironment
      && lib.hasInfix "DSH_GO_GATEWAY_HOST=" agentHostEnvironment
      && lib.hasInfix "DSH_GO_P2P=" agentHostEnvironment
      && !lib.hasInfix "/bad" agentHostEnvironment;
    dshGoAgentHostPackageOverride =
      evaluates agentHostOverrideHome
      && hasPackage mockAgentHost agentHostOverrideHome
      && (
        if isDarwin then
          lib.any (
            arg: lib.hasInfix (mockPath mockAgentHost) arg
          ) agentHostOverrideHome.config.launchd.agents.dsh-go-agent-host.config.ProgramArguments
        else
          lib.hasInfix (mockPath mockAgentHost) (
            textOf agentHostOverrideHome.config.systemd.user.services.dsh-go-agent-host.Service.ExecStart
          )
      );
    dshGoAgentHostCliOnly =
      evaluates agentHostCliHome
      && hasPackage agentHostPackage agentHostCliHome
      && !hasAgentHostService agentHostCliHome;
    dshGoAgentHostInvalidEnvName = !evaluates agentHostInvalidEnvHome;

    # Composition: the default aggregation imports both modules; the host CLI
    # may coexist with the desktop app, but both services cannot own host.json.
    dshGoCliWithGuiAllowed =
      !supportsDshGo
      || (
        evaluates guiCliHome && hasPackage guiPackage guiCliHome && hasPackage agentHostPackage guiCliHome
      );
    dshGoAgentHostMutex = !supportsDshGo || !evaluates mutexHome;

    # dsh-go-relay: enabled on both Linux NixOS systems and overridable.
    dshGoRelayEnabled = evaluatesNixos relayEnabledNixos && relayService.wantedBy != [ ];
    dshGoRelayAarch64Enabled = evaluatesNixos relayEnabledAarch64;
    dshGoRelayDefaultAggregation = evaluatesNixos relayDefaultNixos;
    dshGoRelayEnvironmentFile =
      evaluatesNixos relayEnabledNixos
      && lib.elem "/run/secrets/dsh-go-relay.env" (
        lib.toList (relayService.serviceConfig.EnvironmentFile or [ ])
      );
    dshGoRelayPackageOverride =
      evaluatesNixos relayOverrideNixos
      && lib.hasInfix (mockPath mockRelay) (
        textOf relayOverrideNixos.config.systemd.services.dsh-go-relay.serviceConfig.ExecStart
      );

    # Invalid relay inputs must fail evaluation.
    dshGoRelayInvalidTtl =
      !evaluatesNixos (relayInvalid {
        turnTtlSec = 10;
      });
    dshGoRelayInvalidBasePath =
      !evaluatesNixos (relayInvalid {
        basePath = "relay";
      });
    dshGoRelayInvalidStun =
      !evaluatesNixos (relayInvalid {
        stunUrls = [ "http://bad" ];
      });
    dshGoRelayInvalidTurn =
      !evaluatesNixos (relayInvalid {
        turnUrls = [ "http://bad" ];
      });
    dshGoRelayStoreEnvironmentFile =
      !evaluatesNixos (relayInvalid {
        environmentFile = "/nix/store/00000000000000000000000000000000-secrets.env";
      });
    dshGoRelayRelativeEnvironmentFile =
      !evaluatesNixos (relayInvalid {
        environmentFile = "secrets.env";
      });
    dshGoRelayStoreEnvironmentFileList =
      !evaluatesNixos (relayInvalid {
        environmentFile = [
          "/run/secrets/dsh-go-relay.env"
          "/nix/store/00000000000000000000000000000000-secrets.env"
        ];
      });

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
      dshGoHomeActivation =
        if supportsDshGo then
          builtins.unsafeDiscardStringContext guiHome.activationPackage.drvPath
        else
          null;
      dshGoExtraEnvActivation =
        if supportsDshGo then
          builtins.unsafeDiscardStringContext guiExtraEnvHome.activationPackage.drvPath
        else
          null;
      dshGoAgentHostActivation = builtins.unsafeDiscardStringContext agentHostHome.activationPackage.drvPath;
      dshGoRelaySystem = builtins.unsafeDiscardStringContext relayEnabledNixos.config.system.build.toplevel.drvPath;
      dshGoRelayAarch64System = builtins.unsafeDiscardStringContext relayEnabledAarch64.config.system.build.toplevel.drvPath;
    };
  }
  ''
    mkdir -p "$out"
    printf '%s\n' "$evidence" > "$out/results.json"
  ''
