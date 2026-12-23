{ runCommand, cli }:
runCommand "flutter-sdk-offline-smoke" { nativeBuildInputs = [ cli ]; } ''
  export HOME="$TMPDIR/home" PUB_CACHE="$TMPDIR/pub-cache" CI=true
  mkdir -p "$HOME" "$PUB_CACHE" project
  cp -r ${cli} "$TMPDIR/flutter"
  chmod -R u+w "$TMPDIR/flutter"
  export FLUTTER_ROOT="$TMPDIR/flutter"
  cd project
  printf 'name: offline_smoke\nenvironment:\n  sdk: ">=3.13.0 <4.0.0"\n' > pubspec.yaml
  printf 'void main() => print("offline AOT ok");\n' > main.dart
  flutter --version
  dart pub get --offline
  dart compile exe main.dart -o smoke
  ./smoke
  # VERIFY: Flutter pub get also requires the fixed flutter_tools pub cache.
  touch "$out"
''
