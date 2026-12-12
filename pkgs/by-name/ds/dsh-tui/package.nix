{
  lib,
  buildNpmPackage,
  fetchurl,
  makeWrapper,
  nodejs_24,
  pnpm_11,
  deepseek-harness ? null,
  bash,
  git,
}:
let
  lock = lib.importJSON ./package-lock.json;
  runtimeManifest = builtins.toFile "dsh-tui-runtime-package.json" (builtins.toJSON lock.packages."");
in
buildNpmPackage (finalAttrs: {
  pname = "dsh-tui";
  version = "0.21.1";

  src = fetchurl {
    url = "https://registry.npmjs.org/@deepseek-harness-tui/dsh-tui/-/dsh-tui-${finalAttrs.version}.tgz";
    hash = "sha256-15KrYv/USjcv3l0fY8OLP5fcvUksJX4MTsQP37KIz2o=";
  };

  sourceRoot = "package";
  nodejs = nodejs_24;
  dontNpmBuild = true;
  npmDepsHash = "sha256-XaHYKFKJRuN90puCnHawXwQp7uxDPNj/EUF8iMLDe8w=";
  nativeBuildInputs = [ makeWrapper ];

  # The npm release contains compiled code and bundles @dsh-std and
  # @dsh-tui-vendor packages. Install the remaining runtime dependencies
  # separately, leaving the Harness peers to the host's plugin loader.
  postPatch =
    assert lib.assertMsg (
      finalAttrs.version == lock.version
    ) "Regenerate the dsh-tui runtime dependency lock for ${finalAttrs.version}.";
    ''
      mv package.json package.upstream.json
      mv node_modules bundled-node-modules
      cp ${runtimeManifest} package.json
      cp ${./package-lock.json} package-lock.json
    '';

  installPhase = ''
    runHook preInstall

    mv package.upstream.json package.json
    mv bundled-node-modules/* node_modules/
    rmdir bundled-node-modules

    mkdir -p "$out/lib/dsh-tui" "$out/bin"
    cp -a . "$out/lib/dsh-tui/"

    makeWrapper ${nodejs_24}/bin/node "$out/bin/dsh-tui" \
      --prefix PATH : ${
        lib.makeBinPath (
          [
            nodejs_24
            pnpm_11
            bash
            git
          ]
          ++ lib.optional (deepseek-harness != null) deepseek-harness
        )
      } \
      --add-flags "$out/lib/dsh-tui/bin/dsh-tui.js"

    ln -s dsh-tui "$out/bin/dst"

    runHook postInstall
  '';

  doInstallCheck = true;
  installCheckPhase = ''
    runHook preInstallCheck
    (
      cd "$out/lib/dsh-tui"
      ${lib.getExe nodejs_24} --input-type=module <<'JS'
    import { accessSync } from 'node:fs';
    import manifest from './package.json' with { type: 'json' };
    for (const name of Object.keys(manifest.dependencies)) {
      accessSync(`node_modules/''${name}/package.json`);
    }
    await import('chalk');
    JS
    )
    runHook postInstallCheck
  '';

  meta = {
    description = "Interactive terminal UI for DeepSeek Harness agents, sessions and tools";
    homepage = "https://github.com/ccch1mneyyy/dsh-TUI";
    license = lib.licenses.mit;
    mainProgram = "dsh-tui";
    platforms = [
      "aarch64-darwin"
      "x86_64-linux"
    ];
  };
})
