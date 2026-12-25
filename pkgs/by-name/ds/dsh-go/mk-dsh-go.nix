# Shared builder for DSH Go Linux x64 desktop bundles (stable and preview).
#
# Upstream's v2.2.0 tag has no Linux runner or tarball build script: Linux x64
# desktop support (GTK3 runner, tray, XDG autostart, tarball packaging) landed
# after the tag in commit 48b1b70677da461f33e3f7ca9c9f83266a0694b9 (PR #4125),
# and the release assets were uploaded afterwards. Package the published
# portable bundle as the native runner; the default package additionally builds
# patched Flutter AOT offline and overlays the application assets.
#
# The core protocol is AGPL-3.0-only. Brand and mascot assets in the bundle are
# excluded from AGPL-3.0 by upstream's ASSETS.md. This recipe fetches the
# original bundle directly from upstream. See README.md for redistribution.
#
# useSystemNode (default true) replaces data/node/node with a symlink to
# Nixpkgs' nodejs_22 (22.23.3). Override it to false to keep and autoPatchelf
# the bundled Node 22.24.0 binary instead.
{
  pname,
  version,
  hash,
  description,
  sourceRoot ? "dsh-go-linux-x64-${version}",
  postInstallExtra ? "",
  sourceProvenance ? [ lib.sourceTypes.binaryNativeCode ],
  lib,
  stdenv,
  fetchurl,
  runCommand,
  autoPatchelfHook,
  wrapGAppsHook3,
  makeWrapper,
  glibc,
  jdk17_headless,
  nodejs_22,
  xdg-utils,
  atk,
  cairo,
  fontconfig,
  freetype,
  gdk-pixbuf,
  glib,
  gtk3,
  harfbuzz,
  libGL,
  libX11,
  libXcomposite,
  libXdamage,
  libXext,
  libXfixes,
  libXrandr,
  libayatana-appindicator,
  libayatana-indicator,
  ayatana-ido,
  libdbusmenu-gtk3,
  libdrm,
  libepoxy,
  libgbm,
  libgcrypt,
  libpulseaudio,
  libsecret,
  libxkbcommon,
  mesa,
  pango,
  wayland,
  zlib,
  useSystemNode ? true,
}:

if !(stdenv.hostPlatform.isLinux && stdenv.hostPlatform.isx86_64) then
  null
else
  let
    # Upstream's build-desktop-linux.sh pins this Node release in data/node/node.
    bundledNodeVersion = "22.24.0";
    smokeTest =
      variant: pkg: nodeVersion:
      runCommand "${pkg.name}-smoke-${variant}"
        {
          nativeBuildInputs = [ ];
        }
        ''
          export HOME="$(mktemp -d)"
          export XDG_CACHE_HOME="$HOME/.cache"

          pkg=${pkg}
          bundle="$pkg/libexec/dsh-go"
          wrapper="$pkg/bin/dsh_go"

          test -x "$bundle/dsh_go"
          test -x "$bundle/install-linux.sh"
          test -f "$bundle/dsh-go.desktop"
          test -f "$bundle/lib/libapp.so"
          test -f "$bundle/data/icudtl.dat"
          test -f "$bundle/data/flutter_assets/desktop/app_icon.png"

          # The launcher is a generated wrapper, never a store symlink, and it
          # keeps the caller's PATH while appending only xdg-utils.
          test ! -L "$wrapper"
          grep -Fq "$bundle/dsh_go" "$wrapper"
          grep -Fq '${xdg-utils}/bin' "$wrapper"
          grep -Fq 'XDG_DATA_DIRS' "$wrapper"
          grep -Fq "$pkg/share" "$wrapper"
          grep -Fq 'PATH=''${PATH:+' "$wrapper"

          # System Node is a controlled symlink; the bundled Node stays a
          # regular ELF patched by autoPatchelfHook.
          node="$bundle/data/node/node"
          if [ -L "$node" ]; then
            test "$(readlink "$node")" = '${nodejs_22}/bin/node'
          else
            test -x "$node"
          fi
          test "$("$node" --version)" = "v${nodeVersion}"

          desktop="$pkg/share/applications/io.github.ccch1mneyyy.dsh_go.desktop"
          grep -Fxq "Exec=$wrapper" "$desktop"
          grep -Fxq 'Icon=io.github.ccch1mneyyy.dsh_go' "$desktop"
          grep -Fxq 'StartupWMClass=io.github.ccch1mneyyy.dsh_go' "$desktop"
          test -f "$pkg/share/icons/hicolor/256x256/apps/io.github.ccch1mneyyy.dsh_go.png"

          # Every dynamically linked ELF in the bundle must resolve all NEEDED
          # libraries. libapp.so is Dart AOT (statically linked) and is skipped.
          for elf in "$bundle/dsh_go" "$node" "$bundle"/lib/*.so*; do
            [ -e "$elf" ] || continue
            case "$elf" in
              */libapp.so) continue ;;
            esac
            if ! "${glibc.bin}/bin/ldd" "$elf" > "$HOME/ldd.out" 2>&1; then
              echo "ldd failed for $elf" >&2
              cat "$HOME/ldd.out" >&2
              exit 1
            fi
            if grep -q 'not found' "$HOME/ldd.out"; then
              echo "Unresolved dependency in $elf" >&2
              cat "$HOME/ldd.out" >&2
              exit 1
            fi
          done
          "${glibc.bin}/bin/ldd" "$bundle/lib/libdartjni.so" 2>/dev/null | grep -Fq 'libjvm.so => /nix/store/'

          touch "$out"
        '';
    mkPackage =
      systemNode:
      let
        expectedNodeVersion = if systemNode then nodejs_22.version else bundledNodeVersion;
      in
      stdenv.mkDerivation (finalAttrs: {
        inherit pname version;

        src = fetchurl {
          url = "https://github.com/ccch1mneyyy/dsh-go/releases/download/v${version}/dsh-go-linux-x64-${version}.tar.gz";
          inherit hash;
        };

        inherit sourceRoot;

        nativeBuildInputs = [
          autoPatchelfHook
          wrapGAppsHook3
          makeWrapper
        ];

        buildInputs = [
          stdenv.cc.cc.lib
          atk
          cairo
          fontconfig
          freetype
          gdk-pixbuf
          glib
          gtk3
          harfbuzz
          libGL
          libX11
          libXcomposite
          libXdamage
          libXext
          libXfixes
          libXrandr
          libayatana-appindicator
          libayatana-indicator
          ayatana-ido
          libdbusmenu-gtk3
          libdrm
          libepoxy
          libgbm
          libgcrypt
          libpulseaudio
          libsecret
          libxkbcommon
          mesa
          pango
          wayland
          zlib
          jdk17_headless
        ];

        # Flutter's GTK/GL/secret/pulse/tray backends load these via dlopen.
        runtimeDependencies = [
          libGL
          libayatana-appindicator
          libpulseaudio
          libsecret
        ];

        # Preserve upstream's $ORIGIN RUNPATH entries and keep the bundle
        # relocatable instead of embedding self-referential store paths.
        autoPatchelfFlags = [
          "--preserve-origin"
          "--relativize-rpath"
        ];

        dontConfigure = true;
        dontBuild = true;

        # wrapGAppsHook3 still populates gappsWrapperArgs (schemas, gdk-pixbuf,
        # GIO modules, XDG_DATA_DIRS including $out/share), but its automatic
        # wrapping would also wrap data/node/node and every plugin in libexec.
        # Wrap only the $out/bin launcher in postFixup instead.
        dontWrapGApps = true;

        installPhase = ''
          runHook preInstall

          bundleDir="$out/libexec/dsh-go"
          mkdir -p "$bundleDir" "$out/bin"
          cp -a . "$bundleDir"/
          chmod -R u+w "$bundleDir"

          if ${lib.boolToString systemNode}; then
            rm -f "$bundleDir/data/node/node"
            ln -s "${nodejs_22}/bin/node" "$bundleDir/data/node/node"
          fi

          install -Dm644 "$bundleDir/data/flutter_assets/desktop/app_icon.png" \
            "$out/share/icons/hicolor/256x256/apps/io.github.ccch1mneyyy.dsh_go.png"
          install -Dm644 "$bundleDir/dsh-go.desktop" \
            "$out/share/applications/io.github.ccch1mneyyy.dsh_go.desktop"
          substituteInPlace "$out/share/applications/io.github.ccch1mneyyy.dsh_go.desktop" \
            --replace-fail 'Exec=dsh_go' "Exec=$out/bin/dsh_go" \
            --replace-fail 'Icon=dsh-go' 'Icon=io.github.ccch1mneyyy.dsh_go'

          runHook postInstall
        '';

        postInstall = postInstallExtra;

        preFixup = ''
          # libdartjni.so links libjvm.so and upstream's RUNPATH points at a Temurin
          # path. jdk17_headless keeps libjvm.so under lib/openjdk/lib/server, so add
          # that directory to autoPatchelfHook's search path.
          addAutoPatchelfSearchPath ${jdk17_headless}/lib/openjdk/lib/server
        '';

        postFixup = ''
          makeWrapper "$out/libexec/dsh-go/dsh_go" "$out/bin/dsh_go" \
            "''${gappsWrapperArgs[@]}" \
            --suffix PATH : "${lib.makeBinPath [ xdg-utils ]}"
        '';

        doInstallCheck = true;
        installCheckPhase = ''
          runHook preInstallCheck

          export HOME="$(mktemp -d)"
          export XDG_CACHE_HOME="$HOME/.cache"
          pkg="$out"
          bundle="$pkg/libexec/dsh-go"
          wrapper="$pkg/bin/dsh_go"

          test -x "$bundle/dsh_go"
          test -x "$bundle/install-linux.sh"
          test -f "$bundle/dsh-go.desktop"
          test -f "$bundle/lib/libapp.so"
          test -f "$bundle/data/icudtl.dat"
          test -f "$bundle/data/flutter_assets/desktop/app_icon.png"
          test -f "$pkg/share/icons/hicolor/256x256/apps/io.github.ccch1mneyyy.dsh_go.png"

          test ! -L "$wrapper"
          grep -Fq "$bundle/dsh_go" "$wrapper"
          grep -Fq '${xdg-utils}/bin' "$wrapper"
          grep -Fq 'XDG_DATA_DIRS' "$wrapper"
          grep -Fq "$pkg/share" "$wrapper"
          grep -Fq 'PATH=''${PATH:+' "$wrapper"

          node="$bundle/data/node/node"
          if [ -L "$node" ]; then
            test "$(readlink "$node")" = '${nodejs_22}/bin/node'
          else
            test -x "$node"
          fi
          test "$("$node" --version)" = "v${expectedNodeVersion}"

          desktop="$pkg/share/applications/io.github.ccch1mneyyy.dsh_go.desktop"
          grep -Fxq "Exec=$wrapper" "$desktop"
          grep -Fxq 'Icon=io.github.ccch1mneyyy.dsh_go' "$desktop"
          grep -Fxq 'StartupWMClass=io.github.ccch1mneyyy.dsh_go' "$desktop"

          for elf in "$bundle/dsh_go" "$node" "$bundle"/lib/*.so*; do
            [ -e "$elf" ] || continue
            case "$elf" in
              */libapp.so) continue ;;
            esac
            "${glibc.bin}/bin/ldd" "$elf" > "$HOME/ldd.out" 2>&1 || {
              echo "ldd failed for $elf" >&2
              cat "$HOME/ldd.out" >&2
              exit 1
            }
            if grep -q 'not found' "$HOME/ldd.out"; then
              echo "Unresolved dependency in $elf" >&2
              cat "$HOME/ldd.out" >&2
              exit 1
            fi
          done
          "${glibc.bin}/bin/ldd" "$bundle/lib/libdartjni.so" 2>/dev/null | grep -Fq 'libjvm.so => /nix/store/'

          runHook postInstallCheck
        '';

        passthru.tests = {
          smoke = smokeTest (
            if systemNode then "system-node" else "bundled-node"
          ) finalAttrs.finalPackage expectedNodeVersion;
        };

        meta = {
          inherit description;
          homepage = "https://github.com/ccch1mneyyy/dsh-Go";
          license = lib.licenses.agpl3Only;
          inherit sourceProvenance;
          mainProgram = "dsh_go";
          platforms = [ "x86_64-linux" ];
        };
      });
    package = mkPackage useSystemNode;
    bundledNodePackage = if useSystemNode then mkPackage false else package;
    tests = package.passthru.tests // {
      bundled-node-smoke = smokeTest "bundled-node" bundledNodePackage bundledNodeVersion;
    };
  in
  package
  // {
    inherit tests;
    passthru = package.passthru // {
      inherit tests;
    };
  }
