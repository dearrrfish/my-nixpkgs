# Experimental assembly using the official 2.3.0 runner and native plugins.
# VERIFY: exercise browser sign-in and plugin behavior on a real desktop before
# making this the default. This has not been checked on non-Linux platforms.
{
  callPackage,
  fetchFromGitHub,
  runCommand,
  yq,
  lib,
}:
let
  upstream = fetchFromGitHub {
    owner = "ccch1mneyyy";
    repo = "dsh-Go";
    rev = "6887ed0eb319a85e6316b33834aa3fe3e88939b0";
    hash = "sha256-SAIfWdQtE7VRUJu+phosvryvSG1qgZksfscmgPFJx98=";
  };
  src = runCommand "dsh-go-2.3.0-web-auth-source" { } ''
    cp -r ${upstream} "$out"
    chmod -R u+w "$out"
    cd "$out"
    patch -p1 < ${./this-computer-web-auth.patch}
  '';
  sdkDir = ../../fl/flutter-sdk-3_47_7-archive;
  archive = callPackage (sdkDir + "/package.nix") { };
  cli = callPackage (sdkDir + "/cli.nix") { inherit archive; };
  lock = lib.importJSON (
    runCommand "dsh-go-app-lock.json" { nativeBuildInputs = [ yq ]; } ''
      yq '.' ${upstream}/app/pubspec.lock > "$out"
    ''
  );
  pubCache = callPackage (sdkDir + "/pub-cache.nix") {
    inherit cli;
    extraLock = lock;
  };
  aot = callPackage (sdkDir + "/app-aot.nix") { inherit cli pubCache src; };
  official = callPackage ../dsh-go-2.3.0/package.nix { };
in
official.overrideAttrs (old: {
  pname = "dsh-go-web-auth-experiment";
  postInstall = (old.postInstall or "") + ''
    cp -a "$bundleDir/data/flutter_assets/desktop" "$TMPDIR/desktop"
    rm -rf "$bundleDir/data/flutter_assets"
    mkdir -p "$bundleDir/data/flutter_assets"
    cp -a ${aot}/flutter_assets/. "$bundleDir/data/flutter_assets/"
    chmod u+w "$bundleDir/data/flutter_assets"
    cp -a "$TMPDIR/desktop" "$bundleDir/data/flutter_assets/desktop"
    cp ${aot}/lib/libapp.so "$bundleDir/lib/libapp.so"
    chmod -R u+w "$bundleDir/data/flutter_assets" "$bundleDir/lib/libapp.so"
  '';
})
