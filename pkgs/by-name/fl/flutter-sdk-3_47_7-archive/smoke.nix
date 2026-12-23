{
  runCommand,
  cli,
  pubCache ? null,
  testFlutterSdkDeps ? false,
}:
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
  ${
    if pubCache == null then
      ''
        # VERIFY: Flutter pub get also requires the fixed flutter_tools pub cache.
      ''
    else
      ''
        cp -r ${pubCache}/hosted ${pubCache}/hosted-hashes "$PUB_CACHE/"
        mkdir -p "$FLUTTER_ROOT/packages/flutter_tools/.dart_tool"
        cp ${pubCache}/flutter_tools/.dart_tool/package_config.json "$FLUTTER_ROOT/packages/flutter_tools/.dart_tool/"
        flutter pub get --offline
        ${
          if testFlutterSdkDeps then
            ''
              printf 'name: flutter_offline_smoke\nenvironment:\n  sdk: ">=3.13.0 <4.0.0"\ndependencies:\n  flutter:\n    sdk: flutter\n' > pubspec.yaml
              flutter pub get --offline
            ''
          else
            ""
        }
      ''
  }
  touch "$out"
''
