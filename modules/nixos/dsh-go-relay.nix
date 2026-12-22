{
  config,
  lib,
  pkgs,
  ...
}:
let
  cfg = config.services.dshGoRelay;
  inherit (lib) mkOption types;

  # Runtime environment files are read by the systemd manager before it applies
  # the service's mount namespace (see systemd.exec(5)), so a root-only file
  # works with DynamicUser. They are loaded after the unit's Environment= and
  # override it, so the option contract limits them to credentials. Keep them as
  # absolute runtime strings: path literals would be copied into the Nix store,
  # and store paths cannot hold secrets.
  environmentFiles = if cfg.environmentFile == null then [ ] else lib.toList cfg.environmentFile;
  validEnvironmentFile =
    path:
    builtins.isString path
    && lib.hasPrefix "/" path
    && builtins.match "/+nix/store(/.*)?" path == null
    && builtins.match "[^[:space:][:cntrl:]]+" path != null
    && !(lib.hasInfix ".." path);
  invalidEnvironmentFiles = lib.filter (path: !(validEnvironmentFile path)) environmentFiles;

  stunUrlPattern = "stuns?:[^[:space:][:cntrl:]]+";
  turnUrlPattern = "turns?:[^[:space:][:cntrl:]]+";
  validIceUrl =
    pattern: url: builtins.isString url && builtins.match pattern (lib.toLower url) != null;
  invalidStunUrls = lib.filter (url: !(validIceUrl stunUrlPattern url)) cfg.stunUrls;
  invalidTurnUrls = lib.filter (url: !(validIceUrl turnUrlPattern url)) cfg.turnUrls;

  basePathValid =
    lib.hasPrefix "/" cfg.basePath && builtins.match "[^[:space:][:cntrl:]?#]+" cfg.basePath != null;

  loopbackHosts = [
    "127.0.0.1"
    "::1"
    "localhost"
  ];
in
{
  options.services.dshGoRelay = {
    enable = lib.mkEnableOption "the dsh-Go zero-knowledge blind relay";

    package = mkOption {
      type = types.package;
      default = pkgs.callPackage ../../pkgs/by-name/ds/dsh-go-relay/package.nix { };
      defaultText = lib.literalExpression "pkgs.callPackage ../../pkgs/by-name/ds/dsh-go-relay/package.nix { }";
      description = "The dsh-go-relay package to run.";
    };

    host = mkOption {
      type = types.nonEmptyStr;
      default = "127.0.0.1";
      example = "0.0.0.0";
      description = ''
        Address the relay listens on. The default is loopback-only; expose it
        through a reverse proxy that terminates TLS and forwards WebSocket
        upgrades.
      '';
    };

    port = mkOption {
      type = types.port;
      default = 8787;
      description = ''
        TCP port the relay listens on. The unit runs with `DynamicUser` and no
        capabilities, so a fixed port below 1024 cannot be bound; use a reverse
        proxy for privileged ports.
      '';
    };

    basePath = mkOption {
      type = types.nonEmptyStr;
      default = "/";
      example = "/relay";
      description = "Subpath prefix for health and WebSocket endpoints. Must start with `/`.";
    };

    heartbeatMs = mkOption {
      type = types.ints.positive;
      default = 25000;
      description = "Server-to-host heartbeat interval in milliseconds.";
    };

    maxStreamsPerHost = mkOption {
      type = types.ints.positive;
      default = 64;
      description = "Maximum pending and active streams per host key hash.";
    };

    maxTotalStreams = mkOption {
      type = types.ints.positive;
      default = 1024;
      description = "Maximum pending and active streams across all hosts.";
    };

    stunUrls = mkOption {
      type = types.listOf types.str;
      default = [ ];
      example = [ "stun:stun.example.com:3478" ];
      description = "Optional STUN URLs (`stun:` or `stuns:`) advertised to clients.";
    };

    turnUrls = mkOption {
      type = types.listOf types.str;
      default = [ ];
      example = [ "turn:turn.example.com:3478?transport=udp" ];
      description = "Optional TURN URLs (`turn:` or `turns:`) paired with `TURN_SECRET` from the environment file.";
    };

    turnTtlSec = mkOption {
      type = types.int;
      default = 3600;
      description = "Ephemeral TURN credential lifetime in seconds, between 60 and 86400.";
    };

    environmentFile = mkOption {
      type = types.nullOr (types.either types.str (types.listOf types.str));
      default = null;
      example = "/run/secrets/dsh-go-relay.env";
      description = ''
        Absolute runtime path string, or list of such paths, passed to systemd
        as `EnvironmentFile`. The file is for credentials only: set
        `RELAY_TOKEN` and, when TURN is used, `TURN_SECRET`. There is
        deliberately no plaintext secret option.

        systemd applies the unit's `Environment=` first and reads
        `EnvironmentFile=` afterwards; assignments from the file override the
        unit's `Environment=` (systemd.exec(5)). Do not set `HOST`, `PORT`,
        `BASE_PATH`, `HEARTBEAT_MS`, `MAX_STREAMS_PER_HOST`,
        `MAX_TOTAL_STREAMS`, `STUN_URLS`, `TURN_URLS` or `TURN_TTL_SEC` in the
        file: they would silently override the declarative options above (for
        example `HOST=0.0.0.0` would expose the listener). The unit does not
        pass the relay's `--host`, `--port`, `--base-path` or
        `--heartbeat-ms` CLI flags, so those options are only overridable from
        the file. If multiple files are listed, later files override earlier
        ones.

        Path literals and `/nix/store` paths are rejected because they would put
        secrets in the Nix store. The file is read by the systemd manager before
        service sandboxing is applied, so a root-only file (for example from
        sops-nix) works while `DynamicUser` remains enabled.
      '';
    };

    openFirewall = mkOption {
      type = types.bool;
      default = false;
      description = "Whether to open the relay TCP port in the NixOS firewall.";
    };
  };

  config = lib.mkMerge [
    {
      assertions = [
        {
          assertion = basePathValid;
          message = "services.dshGoRelay.basePath must start with `/` and contain no whitespace, control characters, `?` or `#`.";
        }
        {
          assertion = cfg.turnTtlSec >= 60 && cfg.turnTtlSec <= 86400;
          message = "services.dshGoRelay.turnTtlSec must be between 60 and 86400 seconds.";
        }
        {
          assertion = invalidStunUrls == [ ];
          message = "services.dshGoRelay.stunUrls entries must be `stun:` or `stuns:` URLs without whitespace.";
        }
        {
          assertion = invalidTurnUrls == [ ];
          message = "services.dshGoRelay.turnUrls entries must be `turn:` or `turns:` URLs without whitespace.";
        }
        {
          assertion = invalidEnvironmentFiles == [ ];
          message = ''
            services.dshGoRelay.environmentFile entries must be absolute runtime path
            strings outside /nix/store, without whitespace, control characters or "..".
            Path literals are rejected because they would be copied into the Nix store.
          '';
        }
        {
          assertion = !(cfg.openFirewall && cfg.port == 0);
          message = "services.dshGoRelay.openFirewall requires a fixed services.dshGoRelay.port.";
        }
      ];
    }

    (lib.mkIf cfg.enable {
      warnings =
        lib.optional (environmentFiles == [ ] && !(builtins.elem cfg.host loopbackHosts))
          "services.dshGoRelay: no environmentFile is configured; the relay will accept unauthenticated clients on ${cfg.host}:${toString cfg.port}.";

      networking.firewall.allowedTCPPorts = lib.mkIf cfg.openFirewall [ cfg.port ];

      systemd.services.dsh-go-relay = {
        description = "dsh-Go zero-knowledge blind relay";
        wantedBy = [ "multi-user.target" ];
        after = [ "network.target" ];

        environment = {
          HOST = cfg.host;
          PORT = toString cfg.port;
          BASE_PATH = cfg.basePath;
          HEARTBEAT_MS = toString cfg.heartbeatMs;
          MAX_STREAMS_PER_HOST = toString cfg.maxStreamsPerHost;
          MAX_TOTAL_STREAMS = toString cfg.maxTotalStreams;
          TURN_TTL_SEC = toString cfg.turnTtlSec;
        }
        // lib.optionalAttrs (cfg.stunUrls != [ ]) {
          STUN_URLS = lib.concatStringsSep "," cfg.stunUrls;
        }
        // lib.optionalAttrs (cfg.turnUrls != [ ]) {
          TURN_URLS = lib.concatStringsSep "," cfg.turnUrls;
        };

        serviceConfig = {
          ExecStart = lib.getExe' cfg.package "dsh-go-relay";
          DynamicUser = true;
          Restart = "on-failure";
          RestartSec = 5;
          ProtectSystem = "strict";
          ProtectHome = true;
          PrivateTmp = true;
          NoNewPrivileges = true;
          # V8 JIT requires writable executable memory.
          MemoryDenyWriteExecute = false;

          # VERIFY: start dsh-go-relay.service on a NixOS host and confirm the
          # root-only EnvironmentFile is read by the manager with DynamicUser.

          CapabilityBoundingSet = "";
          PrivateDevices = true;
          ProtectKernelTunables = true;
          ProtectKernelModules = true;
          ProtectControlGroups = true;
          RestrictNamespaces = true;
          RestrictSUIDSGID = true;
          LockPersonality = true;
          SystemCallArchitectures = "native";
          RestrictAddressFamilies = [
            "AF_INET"
            "AF_INET6"
            "AF_UNIX"
          ];
        }
        // lib.optionalAttrs (environmentFiles != [ ]) {
          # systemd reads EnvironmentFile= after Environment=, so variables in
          # the file override the declarative values above (systemd.exec(5)).
          # The option contract keeps the file to credentials only.
          EnvironmentFile = environmentFiles;
        };
      };
    })
  ];
}
