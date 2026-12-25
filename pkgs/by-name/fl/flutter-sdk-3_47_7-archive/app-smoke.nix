# Experimental sandbox check for an application source and its locked pub cache.
{
  runCommand,
  cli,
  pubCache,
  src,
}:
runCommand "flutter-app-offline-pub-smoke" { nativeBuildInputs = [ cli ]; } ''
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
  flutter pub get --offline --enforce-lockfile
  touch "$out"
''
