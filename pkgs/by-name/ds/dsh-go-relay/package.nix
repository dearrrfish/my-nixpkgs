{
  lib,
  stdenvNoCC,
  fetchFromGitHub,
  makeWrapper,
  nodejs_22,
  curl,
  runCommand,
}:
stdenvNoCC.mkDerivation (finalAttrs: {
  pname = "dsh-go-relay";
  version = "2.2.0";

  src = fetchFromGitHub {
    owner = "ccch1mneyyy";
    repo = "dsh-Go";
    rev = "v${finalAttrs.version}";
    hash = "sha256-k5kllXP5Z3EoHRh0hj7W4H/q6AMi8owx3+fLisaGJas=";
  };

  nativeBuildInputs = [ makeWrapper ];
  nativeCheckInputs = [ nodejs_22 ];
  doCheck = true;

  # The relay is plain ESM JavaScript; only install and smoke-test it.
  dontConfigure = true;
  dontBuild = true;

  # Upstream tests use loopback and ephemeral ports only.
  __darwinAllowLocalNetworking = true;

  # VERIFY: build and run tests.smoke on aarch64-linux and aarch64-darwin; only
  # x86_64-linux was built here, while the other systems were evaluated.

  checkPhase = ''
    runHook preCheck
    (
      cd "$src/services/gateway-relay"
      node --test test/*.test.mjs
    )
    runHook postCheck
  '';

  installPhase = ''
    runHook preInstall

    mkdir -p "$out/lib/dsh-go-relay" "$out/bin"
    cp -r \
      "$src/services/gateway-relay/bin" \
      "$src/services/gateway-relay/src" \
      "$src/services/gateway-relay/package.json" \
      "$out/lib/dsh-go-relay/"

    makeWrapper ${nodejs_22}/bin/node "$out/bin/dsh-go-relay" \
      --add-flags "$out/lib/dsh-go-relay/bin/dsh-go-relay.js"

    runHook postInstall
  '';

  doInstallCheck = true;

  installCheckPhase = ''
    runHook preInstallCheck
    "$out/bin/dsh-go-relay" --help | grep -q '^Usage: dsh-go-relay '
    runHook postInstallCheck
  '';

  passthru.tests.smoke =
    runCommand "${finalAttrs.pname}-smoke"
      {
        nativeBuildInputs = [ curl ];
        __darwinAllowLocalNetworking = true;
      }
      ''
        set -eu
        relay="${finalAttrs.finalPackage}/bin/dsh-go-relay"

        "$relay" --help | grep -q '^Usage: dsh-go-relay '

        log="$PWD/dsh-go-relay-smoke.log"
        "$relay" --host 127.0.0.1 --port 0 --base-path /relay >"$log" 2>&1 &
        pid=$!
        cleanup() {
          if kill -0 "$pid" 2>/dev/null; then
            kill -TERM "$pid" 2>/dev/null || true
            sleep 0.2
            kill -KILL "$pid" 2>/dev/null || true
            wait "$pid" 2>/dev/null || true
          fi
          rm -f "$log"
        }
        trap cleanup EXIT

        i=0
        url=""
        while [ "$i" -lt 100 ]; do
          if grep -q '^dsh-go-relay listening on http://' "$log"; then
            url="$(sed -n 's/^dsh-go-relay listening on \(http[^ ]*\).*/\1/p' "$log")"
            break
          fi
          if ! kill -0 "$pid" 2>/dev/null; then
            echo "relay exited before listening:" >&2
            cat "$log" >&2
            exit 1
          fi
          sleep 0.1
          i=$((i + 1))
        done
        if [ -z "$url" ]; then
          echo "relay did not report a listening URL:" >&2
          cat "$log" >&2
          exit 1
        fi
        case "$url" in
          http://127.0.0.1:*/relay) ;;
          *)
            echo "unexpected relay URL: $url" >&2
            exit 1
            ;;
        esac
        port="''${url#http://127.0.0.1:}"
        port="''${port%/relay}"
        base="http://127.0.0.1:$port"

        body="$(curl --fail --silent --show-error "$base/relay/healthz")"
        if [ "$body" != '{"ok":true,"protocol":"dsh-go-relay/1"}' ]; then
          echo "unexpected healthz body: $body" >&2
          exit 1
        fi
        code="$(curl --silent --output /dev/null --write-out '%{http_code}' "$base/healthz")"
        if [ "$code" != "404" ]; then
          echo "expected 404 outside the base path, got $code" >&2
          exit 1
        fi

        kill -TERM "$pid"
        i=0
        while kill -0 "$pid" 2>/dev/null && [ "$i" -lt 100 ]; do
          sleep 0.1
          i=$((i + 1))
        done
        if kill -0 "$pid" 2>/dev/null; then
          kill -KILL "$pid" 2>/dev/null || true
          wait "$pid" 2>/dev/null || true
          echo "relay did not exit on SIGTERM:" >&2
          cat "$log" >&2
          exit 1
        fi
        if ! wait "$pid"; then
          echo "relay exited non-zero after SIGTERM:" >&2
          cat "$log" >&2
          exit 1
        fi
        grep -q 'dsh-go-relay stopped (SIGTERM)' "$log"
        trap - EXIT
        rm -f "$log"
        touch "$out"
      '';

  meta = {
    description = "Zero-knowledge blind WebSocket relay for dsh-Go";
    homepage = "https://github.com/ccch1mneyyy/dsh-Go";
    license = lib.licenses.agpl3Only;
    mainProgram = "dsh-go-relay";
    platforms = lib.platforms.unix;
  };
})
