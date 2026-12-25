# Stable Linux desktop: official 2.3.0 runner and native plugins with a
# locally patched Flutter AOT application. Relay and agent-host remain at 2.2.0.
# VERIFY: when upstream provides both the local browser entry and first pairing,
# remove this combined patch and the AOT overlay; verify real desktop pairing.
{
  callPackage,
  fetchFromGitHub,
  runCommand,
  yq,
  lib,
  useSystemNode ? true,
}:
let
  upstream = fetchFromGitHub {
    owner = "ccch1mneyyy";
    repo = "dsh-Go";
    rev = "6887ed0eb319a85e6316b33834aa3fe3e88939b0";
    hash = "sha256-SAIfWdQtE7VRUJu+phosvryvSG1qgZksfscmgPFJx98=";
  };
  src = runCommand "dsh-go-2.3.0-web-auth-source" { nativeBuildInputs = [ yq ]; } ''
    diff -u <(yq -S '.' ${lockFile}) <(yq -S '.' ${upstream}/app/pubspec.lock) || {
      echo "pubspec.lock.json is out of sync with ${upstream}/app/pubspec.lock" >&2
      exit 1
    }
    cp -r ${upstream} "$out"
    chmod -R u+w "$out"
    cd "$out"
    patch -p1 < ${./this-computer-web-auth.patch}
  '';
  sdkDir = ../../fl/flutter-sdk-3_47_7-archive;
  archive = callPackage (sdkDir + "/package.nix") { };
  cli = callPackage (sdkDir + "/cli.nix") { inherit archive; };
  lockFile = ./pubspec.lock.json;
  lock = lib.importJSON lockFile;
  pubCache = callPackage (sdkDir + "/pub-cache.nix") {
    inherit cli;
    extraLock = lock;
  };
  aot = callPackage (sdkDir + "/app-aot.nix") { inherit cli pubCache src; };
in
callPackage ./mk-dsh-go.nix {
  pname = "dsh-go";
  version = "2.3.0";
  hash = "sha256-mwG/wpVOaMvWedQ/PRVQGEIkvpJkv67rUjg9u2/c9sU=";
  description = "DSH Go Linux x64 desktop companion for the DeepSeek Harness";
  inherit useSystemNode;
  sourceProvenance = [
    lib.sourceTypes.fromSource
    lib.sourceTypes.binaryNativeCode
  ];
  postInstallExtra = ''
    cmp "$bundleDir/data/flutter_assets/AssetManifest.bin" ${aot}/flutter_assets/AssetManifest.bin
    cp -a "$bundleDir/data/flutter_assets/desktop" "$TMPDIR/desktop"
    rm -rf "$bundleDir/data/flutter_assets"
    mkdir -p "$bundleDir/data/flutter_assets"
    cp -a ${aot}/flutter_assets/. "$bundleDir/data/flutter_assets/"
    chmod u+w "$bundleDir/data/flutter_assets"
    cp -a "$TMPDIR/desktop" "$bundleDir/data/flutter_assets/desktop"
    cp ${aot}/lib/libapp.so "$bundleDir/lib/libapp.so"
    chmod -R u+w "$bundleDir/data/flutter_assets" "$bundleDir/lib/libapp.so"
  '';
}
