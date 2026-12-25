{
  config,
  lib,
  pkgs,
  ...
}:
let
  cfg = config.programs.dshGoAgentHost;

  inherit (pkgs.stdenv.hostPlatform) isDarwin isLinux;

  # Upstream's foreground daemon. `serve` listens on 127.0.0.1 and an
  # OS-assigned port, records host.json in ~/.dsh-go/agents, and stops cleanly
  # on SIGTERM. DSH_GO_GATEWAY_HOST only moves the pairing gateway.
  serveArgs = [
    "${cfg.package}/bin/dsh-go-agents"
    "serve"
    "--host"
    "127.0.0.1"
    "--port"
    "0"
  ];

  # systemd does not expand $PATH inside Environment=, so spell out the Nix
  # profiles and system tool directories. extraPackages lets the host find
  # agent CLIs such as claude, codex, dsh and ssh.
  toolPath = lib.makeBinPath (cfg.extraPackages ++ [ pkgs.nodejs_22 ]);
  servicePath = lib.concatStringsSep ":" (
    lib.unique (
      [
        "${config.home.profileDirectory}/bin"
        "/run/current-system/sw/bin"
      ]
      ++ lib.optional isLinux "/etc/profiles/per-user/${config.home.username}/bin"
      ++ [
        "${config.home.homeDirectory}/.local/bin"
        toolPath
      ]
      ++ lib.optionals isDarwin [
        "/opt/homebrew/bin"
        "/usr/local/bin"
      ]
      ++ [
        "/usr/bin"
        "/bin"
        "/usr/sbin"
        "/sbin"
      ]
    )
  );

  # DSH_GO_HOST_SUPERVISED=1 keeps the startup URL (which embeds the login
  # token) off stdout and makes an API-requested restart exit 75 so the service
  # manager starts it again. PATH and DSH_GO_HOST_SUPERVISED are applied after
  # extraEnv so user variables cannot replace PATH or disable that protection.
  serviceEnv =
    (removeAttrs cfg.extraEnv [
      "PATH"
      "DSH_GO_HOST_SUPERVISED"
    ])
    // lib.optionalAttrs (cfg.gatewayHost != null) {
      DSH_GO_GATEWAY_HOST = cfg.gatewayHost;
    }
    // {
      PATH = servicePath;
      DSH_GO_HOST_SUPERVISED = "1";
    };

  # systemd parses each Environment= line with shell-like quoting and C-style
  # escapes, then expands %-specifiers (systemd.exec(5), systemd.syntax(7)).
  # Quote the whole assignment and escape the characters that would otherwise
  # be interpreted so values reach the process verbatim.
  escapeSystemdEnvironment =
    name: value:
    let
      escapedValue =
        lib.replaceStrings [ "\\" "\"" "%" "\n" "\r" "\t" ] [ "\\\\" "\\\"" "%%" "\\n" "\\r" "\\t" ]
          value;
    in
    "\"${name}=${escapedValue}\"";

  invalidEnvNames = lib.filter (name: builtins.match "[A-Za-z_][A-Za-z0-9_]*" name == null) (
    builtins.attrNames serviceEnv
  );
in
{
  options.programs.dshGoAgentHost = {
    enable = lib.mkEnableOption "the DSH Go standalone agent host";

    package = lib.mkOption {
      type = lib.types.package;
      default = pkgs.callPackage ../../pkgs/by-name/ds/dsh-go-agent-host/package.nix { };
      defaultText = lib.literalExpression "pkgs.callPackage ../../pkgs/by-name/ds/dsh-go-agent-host/package.nix { }";
      description = ''
        The `dsh-go-agent-host` package to use; it must provide
        `bin/dsh-go-agents`. The default builds the pinned upstream release
        from source, so no consumer overlay is required.
      '';
    };

    gatewayHost = lib.mkOption {
      type = lib.types.nullOr lib.types.str;
      default = null;
      example = "127.0.0.1";
      description = ''
        Address for `DSH_GO_GATEWAY_HOST`, where the pairing gateway listens
        once a device is paired. `null` leaves the upstream default (every
        interface, with UDP discovery on port 47115). Set `"127.0.0.1"` to
        keep the gateway off other interfaces.
      '';
    };

    extraPackages = lib.mkOption {
      type = lib.types.listOf lib.types.package;
      default = [ ];
      example = [ pkgs.openssh ];
      description = ''
        Packages added to the service `PATH` so the host can discover and run
        agent CLIs such as `claude`, `codex`, `dsh` and `ssh`.
      '';
    };

    extraEnv = lib.mkOption {
      type = lib.types.attrsOf lib.types.str;
      default = { };
      example = {
        DSH_GO_P2P = "0";
      };
      description = ''
        Extra environment variables for the service. Names must match
        `[A-Za-z_][A-Za-z0-9_]*`. `PATH` and `DSH_GO_HOST_SUPERVISED` are
        managed by this module and cannot be overridden. Do not put secrets
        here: they would be copied into the Nix store. Configure relay tokens
        with `dsh-go-agents relay set` instead.
      '';
    };

    service.enable = lib.mkOption {
      type = lib.types.bool;
      default = true;
      description = ''
        Whether to run the agent host as a user service: a systemd user
        service on Linux or a launchd agent on macOS. Disable it to install
        only the `dsh-go-agents` CLI.
      '';
    };
  };

  config = lib.mkIf cfg.enable {
    assertions = [
      {
        # Both manage ~/.dsh-go/agents/host.json. Read the desktop option
        # optionally so this module also evaluates when imported alone.
        assertion = !(cfg.service.enable && (config.programs.dshGo.enable or false));
        message = ''
          programs.dshGo and programs.dshGoAgentHost.service.enable cannot be
          enabled together because both manage ~/.dsh-go/agents/host.json.
          Disable one of them, or set programs.dshGoAgentHost.service.enable =
          false to keep only the dsh-go-agents CLI.
        '';
      }
      {
        assertion = !cfg.service.enable || isLinux || isDarwin;
        message = ''
          programs.dshGoAgentHost.service.enable supports Linux (systemd user
          service) and macOS (launchd agent) only. Set
          programs.dshGoAgentHost.service.enable = false to install only the
          CLI.
        '';
      }
      {
        assertion = invalidEnvNames == [ ];
        message = ''
          programs.dshGoAgentHost.extraEnv variable names must match
          [A-Za-z_][A-Za-z0-9_]*: ${lib.concatStringsSep ", " invalidEnvNames}
        '';
      }
    ];

    home.packages = [ cfg.package ];

    systemd.user.services.dsh-go-agent-host = lib.mkIf (cfg.service.enable && isLinux) {
      Unit = {
        Description = "DSH Go standalone agent host";
        Documentation = [ "https://github.com/ccch1mneyyy/dsh-Go" ];
      };

      Service = {
        Type = "simple";
        ExecStart = lib.escapeShellArgs serveArgs;
        # Exit 0 is a clean SIGTERM shutdown; exit 75 is an API-requested
        # restart that should come back up. Other failures also retry.
        Restart = "on-failure";
        RestartSec = "5s";
        # Let the host stop the agents it runs on SIGTERM before the unit is
        # killed; matches upstream's own systemd autostart unit.
        KillMode = "mixed";
        WorkingDirectory = config.home.homeDirectory;
        # VERIFY: start dsh-go-agent-host.service on a Linux host and confirm
        # extraEnv values with spaces, quotes, backslashes or `%` arrive intact.
        Environment = lib.mapAttrsToList escapeSystemdEnvironment serviceEnv;
      };

      Install.WantedBy = [ "default.target" ];
    };

    launchd.agents.dsh-go-agent-host = lib.mkIf (cfg.service.enable && isDarwin) {
      enable = true;
      config = {
        ProgramArguments = serveArgs;
        RunAtLoad = true;
        # KeepAlive restarts on any exit, including exit 75 after an
        # API-requested restart.
        KeepAlive = true;
        WorkingDirectory = config.home.homeDirectory;
        EnvironmentVariables = serviceEnv;
      };
    };
  };
}
