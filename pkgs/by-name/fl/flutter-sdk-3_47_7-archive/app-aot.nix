# Experimental Linux AOT build using the official SDK and a locked pub cache.
# VERIFY: integrate the output with a matching Linux runner and native plugins,
# then build and exercise the complete patched desktop bundle in a Nix sandbox.
{
  runCommand,
  cli,
  pubCache,
  src,
  sqlite,
  clang,
  pkg-config,
}:
runCommand "flutter-app-linux-aot"
  {
    nativeBuildInputs = [
      cli
      clang
      pkg-config
    ];
  }
  ''
      export HOME="$TMPDIR/home" PUB_CACHE="$TMPDIR/pub-cache" CI=true
      mkdir -p "$HOME" "$PUB_CACHE"
      cp -r ${cli} "$TMPDIR/flutter"
      chmod -R u+w "$TMPDIR/flutter"
      export FLUTTER_ROOT="$TMPDIR/flutter"
      cp -r ${pubCache}/hosted ${pubCache}/hosted-hashes "$PUB_CACHE/"
      mkdir -p "$FLUTTER_ROOT/packages/flutter_tools/.dart_tool"
      cp ${pubCache}/flutter_tools/.dart_tool/package_config.json "$FLUTTER_ROOT/packages/flutter_tools/.dart_tool/"
      cp -r ${src} "$TMPDIR/source"
      chmod -R u+w "$TMPDIR/source"
      cd "$TMPDIR/source/app"
      cat >> pubspec.yaml <<'EOF'
    hooks:
      user_defines:
        sqlite3:
          source: system
          name: ${sqlite.out}/lib/libsqlite3.so.0
    EOF
      flutter pub get --offline --enforce-lockfile
      mkdir -p "$out"
      flutter assemble --no-version-check --output="$out" \
        -dTargetPlatform=linux-x64 -dBuildMode=release -dTargetFile=lib/main.dart \
        -dTrackWidgetCreation=false -dTreeShakeIcons=false -dDartObfuscation=false \
        release_bundle_linux-x64_assets
      test -f "$out/lib/libapp.so"
      test -f "$out/flutter_assets/AssetManifest.bin"
  ''
