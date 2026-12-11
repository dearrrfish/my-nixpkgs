# The stable release publishes a single signed aarch64-darwin executable.
# Linux stays on the upstream AskHuman flake, so this package only exists on
# Darwin: the by-name flattener drops a null package from other systems' outputs.
{
  lib,
  stdenv,
  fetchurl,
}:
if !stdenv.hostPlatform.isDarwin then
  null
else
  stdenv.mkDerivation (finalAttrs: {
    pname = "askhuman";
    version = "0.20.1";

    # Release tag v0.20.1; the archive holds only the `AskHuman` executable.
    src = fetchurl {
      url = "https://github.com/Naituw/AskHuman/releases/download/v${finalAttrs.version}/AskHuman-aarch64-apple-darwin-v${finalAttrs.version}.tar.gz";
      hash = "sha256-JKmLghRQ8X1p228WcymDW2XXYEY/urULSnc5ZclJEPk=";
    };

    # The archive has no top-level directory, so unpack in the build directory.
    sourceRoot = ".";

    # Keep the release's Developer ID signature: stripping invalidates it and
    # the Darwin fixup hook would then replace it with an ad-hoc signature.
    dontStrip = true;
    dontConfigure = true;
    dontBuild = true;

    installPhase = ''
      runHook preInstall
      install -Dm755 AskHuman "$out/bin/AskHuman"
      runHook postInstall
    '';

    meta = {
      description = "Human-in-the-loop interaction tool for AI agents";
      homepage = "https://github.com/Naituw/AskHuman";
      license = lib.licenses.mit;
      mainProgram = "AskHuman";
      platforms = [ "aarch64-darwin" ];
    };
  })
