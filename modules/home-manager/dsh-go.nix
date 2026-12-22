{
  config,
  lib,
  pkgs,
  ...
}:
let
  cfg = config.programs.dshGo;
  inherit (pkgs.stdenv.hostPlatform) isLinux isx86_64;

  # Upstream publishes the desktop bundle for Linux x64 only.
  supported = isLinux && isx86_64;
  desktopId = "io.github.ccch1mneyyy.dsh_go";

  # PATH is managed by the package wrapper: it keeps the caller's PATH and only
  # appends xdg-utils. Ignore it in extraEnv so a user value cannot drop the
  # rest of the session PATH.
  extraEnv = removeAttrs cfg.extraEnv [ "PATH" ];

  # Apply extraEnv on top of the package's own GApps/PATH wrapper. The share
  # tree is copied so icons and desktop entries keep resolving, and desktop
  # entries that pointed at the original wrapper are retargeted to this one.
  mkExtraEnvPackage =
    pkg:
    pkgs.runCommand "${pkg.name or "dsh-go"}-dsh-go-extra-env"
      {
        nativeBuildInputs = [ pkgs.makeWrapper ];
      }
      ''
        mkdir -p "$out/bin"
        makeWrapper "${pkg}/bin/dsh_go" "$out/bin/dsh_go" \
          ${lib.concatStringsSep " \\\n          " (
            lib.mapAttrsToList (
              name: value: "--set ${lib.escapeShellArg name} ${lib.escapeShellArg value}"
            ) extraEnv
          )}

        if [ -d "${pkg}/share" ]; then
          cp -a "${pkg}/share" "$out/share"
          # Store files and directories are read-only; make the copy writable
          # so rewriting the desktop entries in place does not depend on
          # substituteInPlace's own chmod.
          chmod -R u+w "$out/share"
          for desktop in "$out"/share/applications/*.desktop; do
            [ -e "$desktop" ] || continue
            if grep -Fq "Exec=${pkg}/bin/dsh_go" "$desktop"; then
              substituteInPlace "$desktop" \
                --replace-fail "Exec=${pkg}/bin/dsh_go" "Exec=$out/bin/dsh_go"
            fi
          done
        fi
      '';

  effectivePackage = if extraEnv == { } then cfg.package else mkExtraEnvPackage cfg.package;

  autostartDesktop = ''
    [Desktop Entry]
    Type=Application
    Version=1.0
    Name=DSH Go
    Comment=DeepSeek Harness desktop companion
    Exec=${effectivePackage}/bin/dsh_go${lib.optionalString cfg.autostart.minimized " --minimized"}
    Icon=${desktopId}
    Terminal=false
    Categories=Development;Utility;Network;
    StartupNotify=true
    StartupWMClass=${desktopId}
    X-GNOME-Autostart-enabled=true
  '';
in
{
  options.programs.dshGo = {
    enable = lib.mkEnableOption "the DSH Go Linux desktop companion";

    package = lib.mkOption {
      type = lib.types.nullOr lib.types.package;
      default = pkgs.callPackage ../../pkgs/by-name/ds/dsh-go/package.nix { };
      defaultText = lib.literalExpression "pkgs.callPackage ../../pkgs/by-name/ds/dsh-go/package.nix { }";
      description = ''
        The `dsh-go` package to use; it must provide `bin/dsh_go` together with
        the Freedesktop desktop entry and icon under `share/`. The default
        builds the pinned Linux x64 bundle with the Nixpkgs Node 22 runtime, so
        no consumer overlay is required. It evaluates to `null` on unsupported
        platforms, where enabling this module is rejected by an assertion. Set
        `useSystemNode = false` when calling the package to keep upstream's
        bundled Node 22.24.0 binary instead.
      '';
    };

    autostart.enable = lib.mkOption {
      type = lib.types.bool;
      default = false;
      description = ''
        Install a declarative XDG autostart entry at
        `$XDG_CONFIG_HOME/autostart/dsh-go.desktop` pointing at the immutable
        package path. Leave the in-app "launch at sign-in" toggle disabled while
        this is enabled: the app writes the same file with a hashed
        `/nix/store` path that becomes stale after garbage collection.
      '';
    };

    autostart.minimized = lib.mkOption {
      type = lib.types.bool;
      default = true;
      description = ''
        Start DSH Go with `--minimized` (directly to the tray) from the
        declarative autostart entry.
      '';
    };

    extraEnv = lib.mkOption {
      type = lib.types.attrsOf lib.types.str;
      default = { };
      example = {
        GDK_BACKEND = "wayland";
        DSH_GO_GATEWAY_HOST = "127.0.0.1";
      };
      description = ''
        Extra environment variables for the HM-installed `dsh_go` launcher, its
        desktop entry and the declarative autostart entry. `PATH` is managed by
        the package wrapper and is ignored here. Do not put secrets here: they
        would be copied into the Nix store.
      '';
    };
  };

  config = lib.mkIf cfg.enable {
    assertions = [
      {
        assertion = supported && cfg.package != null;
        message =
          if !supported then
            ''
              programs.dshGo is available only on x86_64-linux. The upstream DSH Go
              desktop bundle is published for Linux x64 only. Set
              programs.dshGo.enable = false on this system (on aarch64-darwin, use
              programs.dshGoAgentHost instead).
            ''
          else
            ''
              programs.dshGo.package must be a package (not null) on x86_64-linux.
            '';
      }
    ];

    home.packages = lib.optionals (supported && cfg.package != null) [ effectivePackage ];

    xdg.configFile."autostart/dsh-go.desktop" =
      lib.mkIf (cfg.autostart.enable && supported && cfg.package != null)
        {
          text = autostartDesktop;
          force = true;
        };
  };
}
