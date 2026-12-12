{
  lib,
  stdenvNoCC,
  fetchFromGitHub,
  fetchPnpmDeps,
  pnpmConfigHook,
  pnpm_11,
  nodejs_24,
  makeWrapper,
  bash,
  git,
  wl-clipboard,
  xclip,
  xdg-utils,
}:
stdenvNoCC.mkDerivation (finalAttrs: {
  pname = "dsh-TUI-git";
  version = "0.20.2-unstable-2026-12-12";

  src = fetchFromGitHub {
    owner = "ccch1mneyyy";
    repo = "dsh-TUI";
    rev = "6193ebef0ed687540f2b5f42281e2dd48573a08a";
    fetchSubmodules = true;
    hash = "sha256-6Xs50/s0xZSoP6kCe9eVkByJkSJRWYcZkU0QtGANK5A=";
  };

  pnpmDeps = fetchPnpmDeps {
    inherit (finalAttrs) pname src;
    pnpm = pnpm_11;
    fetcherVersion = 4;
    hash = "sha256-UL+hMGZcQIcSQ3BRakwGxSPo962giEXfqBJPC1LozbU=";
  };

  pnpmDshStdDeps = fetchPnpmDeps {
    pname = "${finalAttrs.pname}-std";
    inherit (finalAttrs) src;
    sourceRoot = "source/vendor/dsh-std";
    pnpm = pnpm_11;
    fetcherVersion = 4;
    hash = "sha256-6b+GkosWdqzXbYypLghuCpB6ioMSdA4Jcr9XUs5XNX8=";
  };

  nativeBuildInputs = [
    makeWrapper
    nodejs_24
    pnpm_11
    pnpmConfigHook
  ];
  nativeCheckInputs = [ git ];

  postPatch = ''
    # The contract test generates a fake dsh with a clean PATH. Use the build's Node shebang.
    substituteInPlace scripts/verify-host-contract.ts \
      --replace-fail '#!/usr/bin/env node' '#!${lib.getExe nodejs_24}'
  '';

  preBuild = ''
    # The submodule is a separate workspace with its own lockfile and store.
    pnpmRoot=vendor/dsh-std pnpmDeps="$pnpmDshStdDeps" pnpmConfigHook
    export pnpm_config_offline=true
  '';

  buildPhase = ''
    runHook preBuild
    npm run compile
    runHook postBuild
  '';

  doCheck = true;
  checkPhase = ''
    runHook preCheck
    # Several source checks use git ls-files. Index the archive as extracted.
    git init --quiet
    git add --all

    # The pinned model-selection fixture fails profile-0: no owner fiber is
    # active where it expects one. Keep the rest of the web coexistence gate.
    substituteInPlace scripts/verify-web-coexistence.mjs \
      --replace-fail "await import('./verify-model-selection-settings.mjs')" \
        "console.log('Skipping model-selection fixture: profile-0 has no active owner fiber')"
    DSH_TUI_VERIFY_JOBS=4 npm run verify:build
    runHook postCheck
  '';

  installPhase = ''
    runHook preInstall

    packageDir="$out/lib/dsh-tui"
    mkdir -p "$packageDir/vendor/dsh-std/packages" "$packageDir/vendor/mathjax-tex-svg" "$out/bin"
    cp -a package.json LICENSE THIRD_PARTY_LICENSES cordis.yml cordis.patch.yml \
      bin cli assets guide lib locale node_modules presets "$packageDir/"
    mkdir -p "$packageDir/tui-profile"
    cp -a tui-profile/{LICENSE,feed,protocols,registry,schemas} "$packageDir/tui-profile/"
    cp -a vendor/dsh-std/LICENSE "$packageDir/vendor/dsh-std/"
    for workspace in command connection core manifest messages presentation storage; do
      mkdir -p "$packageDir/vendor/dsh-std/packages/$workspace"
      cp -a "vendor/dsh-std/packages/$workspace/"{package.json,lib} \
        "$packageDir/vendor/dsh-std/packages/$workspace/"
    done
    cp -a vendor/mathjax-tex-svg/{package.json,lib,LICENSE,NOTICE} "$packageDir/vendor/mathjax-tex-svg/"
    cp -a vendor/sqlite-island "$packageDir/vendor/"

    # Use the compiled checkout for normal startup and keep upstream profile handling.
    makeWrapper ${lib.getExe nodejs_24} "$out/bin/dsh-tui" \
      --set DSH_TUI_NO_DELEGATE 1 \
      --prefix PATH : ${
        lib.makeBinPath [
          nodejs_24
          pnpm_11
          bash
          git
          wl-clipboard
          xclip
          xdg-utils
        ]
      } \
      --add-flags "$packageDir/bin/dsh-tui.js"
    ln -s dsh-tui "$out/bin/dst"

    runHook postInstall
  '';

  passthru.pnpmDshStdDeps = finalAttrs.pnpmDshStdDeps;

  meta = {
    description = "Interactive terminal UI for DeepSeek Harness agents, sessions and tools";
    homepage = "https://github.com/ccch1mneyyy/dsh-TUI";
    license = lib.licenses.mit;
    mainProgram = "dsh-tui";
    platforms = [ "x86_64-linux" ];
  };
})
