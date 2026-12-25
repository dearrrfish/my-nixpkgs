{
  lib,
  stdenvNoCC,
  fetchFromGitHub,
  makeWrapper,
  nodejs_22,
}:
stdenvNoCC.mkDerivation (finalAttrs: {
  pname = "dsh-go-agent-host";
  version = "2.2.0";

  # Release tag v2.2.0. The archive contains the whole repository; only the
  # self-contained runtime/agent-host package is installed below.
  src = fetchFromGitHub {
    owner = "ccch1mneyyy";
    repo = "dsh-Go";
    tag = "v${finalAttrs.version}";
    hash = "sha256-k5kllXP5Z3EoHRh0hj7W4H/q6AMi8owx3+fLisaGJas=";
  };

  nativeBuildInputs = [ makeWrapper ];

  # A pure Node.js ESM package with no npm dependencies and no build step.
  dontConfigure = true;
  dontBuild = true;

  installPhase = ''
    runHook preInstall

    mkdir -p "$out/lib/dsh-go-agent-host" "$out/bin"
    cp -a runtime/agent-host/bin runtime/agent-host/lib runtime/agent-host/package.json "$out/lib/dsh-go-agent-host/"
    install -Dm644 runtime/agent-host/LICENSE "$out/share/licenses/dsh-go-agent-host/LICENSE"

    makeWrapper ${nodejs_22}/bin/node "$out/bin/dsh-go-agents" \
      --add-flags "$out/lib/dsh-go-agent-host/bin/dsh-go-agents.js" \
      --suffix PATH : ${lib.makeBinPath [ nodejs_22 ]}

    runHook postInstall
  '';

  doInstallCheck = true;
  installCheckPhase = ''
    runHook preInstallCheck
    # --version reads the installed package.json and loads every top-level
    # module, without starting a host or printing its startup token.
    test -n "$("$out/bin/dsh-go-agents" --version)"
    runHook postInstallCheck
  '';

  meta = {
    description = "Standalone external-agent host for DSH Go, managing Claude Code, Codex and ACP sessions";
    homepage = "https://github.com/ccch1mneyyy/dsh-Go";
    license = lib.licenses.agpl3Only;
    mainProgram = "dsh-go-agents";
    platforms = lib.platforms.unix;
  };
})
