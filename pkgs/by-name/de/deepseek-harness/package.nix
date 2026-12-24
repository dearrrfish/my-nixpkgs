{
  lib,
  stdenv,
  fetchFromGitHub,
  nodejs_24,
  pnpm_11,
  pnpmConfigHook,
  fetchPnpmDeps,
  makeWrapper,
  python3,
  node-gyp,
  pkgsMusl,
  bash,
  git,
}:
let
  nodejs = nodejs_24;
  pnpm = pnpm_11.override { nodejs-slim = nodejs; };
in
stdenv.mkDerivation (
  finalAttrs:
  let
    sourceRevision =
      if builtins.stringLength finalAttrs.src.rev == 40 then
        finalAttrs.src.rev
      else
        builtins.hashString "sha1" finalAttrs.src.rev;
  in
  {
    pname = "deepseek-harness";
    # Tracks upstream releases; keep in sync with apps/cli/package.json at `rev`.
    version = "0.4.0-alpha.1";

    src = fetchFromGitHub {
      owner = "deepseek-ai";
      repo = "deepseek-harness";
      rev = "dsh-v0.4.0-alpha.1";
      hash = "sha256-kXV4F9cM/R9047MzdGiyWucnOhs5N5v2RB+0F+KKGyU=";
    };

    pnpmDeps = fetchPnpmDeps {
      inherit (finalAttrs) pname version src;
      inherit pnpm;
      fetcherVersion = 4;
      hash = "sha256-H/Zn7G5JftRR2nVNnaHdBH67NSPlE149IUaHpLkx754=";
      # pnpm 11 must use our locked manager, not download upstream's patch version.
      pnpm_config_pm_on_fail = "ignore";
    };

    # Keep the pinned Node and upstream loader checks; avoid unsupported native
    # accessor probing for internals already exposed by the runtime wrapper.
    patches = [
      ./exposed-internals.patch
      # Web resolves plugin-registered copy for custom Agent preset names.
      ./localize-preset-display.patch
      # Async resources created during activation can outlive their HMR transaction.
      ./hmr-transaction-lifetime.patch
    ];

    nativeBuildInputs = [
      nodejs
      pnpm
      pnpmConfigHook
      makeWrapper
      python3
      node-gyp
    ];

    pnpm_config_pm_on_fail = "ignore";
    ELECTRON_SKIP_BINARY_DOWNLOAD = "1";
    PLAYWRIGHT_SKIP_BROWSER_DOWNLOAD = "1";
    LEFTHOOK = "0";
    # GitHub archives omit .git; upstream supports explicit client provenance.
    DSH_CLIENT_COMMIT_HASH = sourceRevision;
    npm_config_nodedir = nodejs;
    npm_config_python = "${python3}/bin/python3";

    postPatch = ''
      substituteInPlace packages/terminal/terminal-bash/src/config.ts \
        --replace-fail "DEFAULT_BASH_SHELL = '/bin/bash'" "DEFAULT_BASH_SHELL = '${bash}/bin/bash'"
    ''
    # The static fallback compiler only exists for Linux; Darwin builds the flock
    # addon with the stdenv clang and Mach-O flags the upstream script selects.
    + lib.optionalString stdenv.hostPlatform.isLinux ''
      substituteInPlace native/system/scripts/build.ts \
        --replace-fail "'musl-gcc'" "'${pkgsMusl.stdenv.cc}/bin/cc'"
    '';

    preConfigure = ''
      export HOME="$TMPDIR/home"
      mkdir -p "$HOME"
      echo "dsh dependency install: $(command -v pnpm) $(pnpm --version)"
    '';

    buildPhase = ''
      runHook preBuild
      # Build the patched PTY against Nix's Node headers without fetching prebuilts.
      (
        cd node_modules/.pnpm/node-pty@*/node_modules/node-pty
        node-gyp rebuild
      )
      echo "dsh nested builds: $(command -v pnpm) $(pnpm --version)"
      pnpm run build
      # The aggregate build only builds the host flock addon, not the launcher.
      pnpm --dir native/system run build:native
      runHook postBuild
    '';

    doCheck = true;
    # VERIFY: Finish the x86_64-linux package build once the build filesystem has space.
    # VERIFY: Run the full HMR suite with a Node build supported by the native
    # addon. package-manifest.spec.ts calls the addon directly on this version.
    checkPhase = ''
      runHook preCheck
      # Vitest's project config controls the fork flags. Match the CLI wrapper.
      substituteInPlace vitest.config.ts \
        --replace-fail 'execArgv: vitestExecArgv,' "execArgv: [...vitestExecArgv, '--expose-internals'],"
      node node_modules/vitest/vitest.mjs run packages/boot/hmr/tests/coordination.spec.ts
      runHook postCheck
    '';

    installPhase = ''
      runHook preInstall
      mkdir -p "$out/lib/deepseek-harness" "$out/bin"
      cp -a . "$out/lib/deepseek-harness/"
      makeWrapper ${nodejs}/bin/node "$out/bin/dsh" \
        --prefix PATH : ${
          lib.makeBinPath [
            nodejs
            pnpm
            bash
            git
          ]
        } \
        --add-flags --expose-internals \
        --add-flags "$out/lib/deepseek-harness/apps/cli/lib/bin.js"
      mkdir -p "$out/share/deepseek-harness"
      printf '%s\n' ${
        lib.escapeShellArg (
          builtins.toJSON {
            inherit (finalAttrs) version;
            inherit sourceRevision;
          }
        )
      } \
        > "$out/share/deepseek-harness/source.json"
      runHook postInstall
    '';

    # Keep the complete workspace layout: built-in profiles resolve via apps/cli.
    dontStrip = true;

    passthru = {
      inherit pnpm;
      inherit sourceRevision;
    };

    meta = {
      description = "DeepSeek Harness agent CLI, built from source with mutable user plugin profiles";
      homepage = "https://github.com/deepseek-ai/deepseek-harness";
      license = lib.licenses.mit;
      maintainers = [ ];
      mainProgram = "dsh";
      platforms = [
        "aarch64-darwin"
        "x86_64-linux"
      ];
    };
  }
)
