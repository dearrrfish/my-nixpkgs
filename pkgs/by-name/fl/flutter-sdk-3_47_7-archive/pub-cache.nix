# Experimental offline cache for the official SDK's own flutter_tools lockfile.
{
  lib,
  runCommand,
  yq,
  pub2nix,
  fetchurl,
  cli,
  extraLock ? null,
}:
let
  lockFile = ./flutter-tools-pubspec.lock.json;
  lock = lib.importJSON lockFile;
  data = pub2nix.readPubspecLock {
    src = cli;
    packageRoot = "packages/flutter_tools";
    pubspecLock = lock;
  };
  extraPackages =
    if extraLock == null then
      { }
    else
      lib.filterAttrs (_: pkg: pkg.source == "hosted") extraLock.packages;
  extraSources = lib.mapAttrs (
    name: pkg:
    if
      lock.packages ? ${name}
      && lock.packages.${name}.version == pkg.version
      && lock.packages.${name}.description.sha256 == pkg.description.sha256
    then
      data.dependencySources.${name}
    else
      let
        archive = fetchurl {
          name = "pub-${name}-${pkg.version}.tar.gz";
          url = "${pkg.description.url}/packages/${pkg.description.name}/versions/${pkg.version}.tar.gz";
          sha256 = pkg.description.sha256;
        };
      in
      runCommand "pub-${name}-${pkg.version}" { } ''
        mkdir -p "$out"
        tar xf ${archive} -C "$out"
      ''
  ) extraPackages;
  config = pub2nix.generatePackageConfig {
    pname = "flutter-tools";
    dependencies = builtins.attrNames data.dependencySources;
    inherit (data) dependencySources;
  };
in
assert lib.all (pkg: pkg.source == "hosted" && pkg.description.url == "https://pub.dev") (
  builtins.attrValues lock.packages
);
assert lib.all (pkg: pkg.description.url == "https://pub.dev") (builtins.attrValues extraPackages);
runCommand "flutter-tools-offline-pub-cache" { nativeBuildInputs = [ yq ]; } ''
  diff -u <(yq -S '.' ${lockFile}) <(yq -S '.' ${cli}/packages/flutter_tools/pubspec.lock) || {
    echo "flutter-tools-pubspec.lock.json is out of sync with ${cli}/packages/flutter_tools/pubspec.lock" >&2
    exit 1
  }
  mkdir -p "$out/hosted/pub.dev" "$out/hosted-hashes/pub.dev" "$out/flutter_tools/.dart_tool"
  ${lib.concatStringsSep "\n" (
    lib.mapAttrsToList (name: src: ''
      ln -s ${src} "$out/hosted/pub.dev/${name}-${lock.packages.${name}.version}"
      printf '%s' '${
        lock.packages.${name}.description.sha256
      }' > "$out/hosted-hashes/pub.dev/${name}-${lock.packages.${name}.version}.sha256"
    '') data.dependencySources
  )}
  ${lib.concatStringsSep "\n" (
    lib.mapAttrsToList (name: src: ''
      ln -sfn ${src} "$out/hosted/pub.dev/${name}-${extraPackages.${name}.version}"
      printf '%s' '${
        extraPackages.${name}.description.sha256
      }' > "$out/hosted-hashes/pub.dev/${name}-${extraPackages.${name}.version}.sha256"
    '') extraSources
  )}
  cp ${config} "$out/flutter_tools/.dart_tool/package_config.json"
''
