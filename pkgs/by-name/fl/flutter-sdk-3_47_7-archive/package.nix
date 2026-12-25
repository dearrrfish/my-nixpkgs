# Official prebuilt SDK archive, pinned separately for consumers that need the
# exact Flutter/Dart versions used by the DSH Go 2.3.0 toolchain. This is a
# source artifact, not a runnable or Nix-patched Flutter SDK.
{
  fetchurl,
  lib,
  stdenv,
}:
if !(stdenv.hostPlatform.isLinux && stdenv.hostPlatform.isx86_64) then
  null
else
  fetchurl {
    name = "flutter-linux-3.47.7-stable.tar.xz";
    url = "https://storage.googleapis.com/flutter_infra_release/releases/stable/linux/flutter_linux_3.47.7-stable.tar.xz";
    # https://storage.googleapis.com/flutter_infra_release/releases/releases_linux.json
    hash = "sha256-r3RV9UDflRGEx5U/vjz4hHZudUHaz4Vx+fWC2wPdYjA=";

    meta = {
      description = "Official Flutter 3.47.7 Linux x64 SDK archive";
      homepage = "https://flutter.dev";
      license = lib.licenses.bsd3;
      sourceProvenance = [ lib.sourceTypes.binaryNativeCode ];
      platforms = [ "x86_64-linux" ];
    };
  }
