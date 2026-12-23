# Linux CLI built from the pinned official SDK archive. This deliberately keeps
# upstream's precompiled tools snapshot and Linux engine artifacts together.
# VERIFY: Flutter pub get needs a fixed flutter_tools package config and its
# dependencies; the release archive alone does not contain that pub cache.
# Only Dart and Linux engine binaries are patched. Commands that update stamps
# require a writable SDK copy, as exercised by smoke.nix.
{
  lib,
  stdenv,
  autoPatchelfHook,
  makeWrapper,
  xz,
  gitMinimal,
  which,
  zlib,
  libGL,
  gtk3,
  pango,
  atk,
  cairo,
  glib,
  libepoxy,
  fontconfig,
  archive,
}:
stdenv.mkDerivation {
  pname = "flutter-sdk-cli";
  version = "3.47.7";
  src = archive;
  nativeBuildInputs = [
    autoPatchelfHook
    makeWrapper
    xz
  ];
  buildInputs = [
    stdenv.cc.cc.lib
    zlib
    libGL
    gtk3
    pango
    atk
    cairo
    glib
    libepoxy
    fontconfig
  ];
  dontConfigure = true;
  dontBuild = true;
  dontAutoPatchelf = true;
  installPhase = ''
    runHook preInstall
    mkdir -p "$out"
    cp -r . "$out/"
    chmod -R u+w "$out"
    autoPatchelf "$out/bin/cache/dart-sdk" "$out/bin/cache/artifacts/engine/linux-x64" "$out/bin/cache/artifacts/engine/linux-x64-profile" "$out/bin/cache/artifacts/engine/linux-x64-release"
    rm "$out/bin/flutter" "$out/bin/dart"
    ln -s "$out/bin/cache/dart-sdk/bin/dart" "$out/bin/dart"
    makeWrapper "$out/bin/dart" "$out/bin/flutter" \
      --set-default FLUTTER_ROOT "$out" \
      --set FLUTTER_ALREADY_LOCKED true \
      --prefix PATH : '${
        lib.makeBinPath [
          gitMinimal
          which
        ]
      }' \
      --add-flags "--disable-dart-dev $out/bin/cache/flutter_tools.snapshot"
    runHook postInstall
  '';
  doInstallCheck = true;
  installCheckPhase = ''
    runHook preInstallCheck
    export HOME="$TMPDIR/home" PUB_CACHE="$TMPDIR/pub-cache" CI=true
    mkdir -p "$HOME" "$PUB_CACHE"
    "$out/bin/flutter" --version
    "$out/bin/dart" --version
    runHook postInstallCheck
  '';
  meta = {
    description = "Flutter 3.47.7 Linux SDK CLI from the official archive";
    homepage = "https://flutter.dev";
    license = lib.licenses.bsd3;
    sourceProvenance = [ lib.sourceTypes.binaryNativeCode ];
    platforms = [ "x86_64-linux" ];
    mainProgram = "flutter";
  };
}
