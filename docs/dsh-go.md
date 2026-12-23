# DSH Go (`ds/dsh-go`, `ds/dsh-go-2.3.0`, `ds/dsh-go-prerelease`, `ds/dsh-go-relay`, `ds/dsh-go-agent-host`)

[DSH Go](https://github.com/ccch1mneyyy/dsh-Go) is packaged as three stable
packages with matching modules, so the desktop app, the blind relay, and the
headless agent host can be enabled independently. Two optional desktop outputs expose the preview channel and the unmodified
upstream 2.3.0 bundle retained for existing consumers:

| Package | Module | Option | Package platforms |
| --- | --- | --- | --- |
| `ds/dsh-go` | Home Manager `homeManagerModules.dshGo` | `programs.dshGo` | `x86_64-linux` only |
| `ds/dsh-go-2.3.0` | none (override `programs.dshGo.package`) | — | `x86_64-linux` only |
| `ds/dsh-go-prerelease` | none (override `programs.dshGo.package`) | — | `x86_64-linux` only |
| `ds/dsh-go-relay` | NixOS `nixosModules.dshGoRelay` | `services.dshGoRelay` | all flake systems |
| `ds/dsh-go-agent-host` | Home Manager `homeManagerModules.dshGoAgentHost` | `programs.dshGoAgentHost` | all flake systems |

All three modules are disabled by default, expose a `package` override, and are
imported by `homeManagerModules.default` or `nixosModules.default`. Their
defaults use `pkgs.callPackage` against the pinned Nixpkgs, so a consumer does
not need the overlay; with the overlay enabled, `pkgs.local."ds/dsh-go"` and
friends can be assigned to `package` explicitly.

The default desktop combines the upstream v2.3.0 Linux x64 bundle and native
plugins with a locally patched Flutter AOT application built offline. The relay
and agent host remain pinned to `v2.2.0` and run on Nixpkgs' `nodejs_22`.
The default, unmodified 2.3.0, and preview desktop packages share
`pkgs/by-name/ds/dsh-go/mk-dsh-go.nix` and default to `useSystemNode = true`
(symlinks the bundled Node path to Nixpkgs' `nodejs_22`); pass
`useSystemNode = false` to keep and patch upstream's bundled Node 22.24.0.

```sh
nix build '.#packages.x86_64-linux."ds/dsh-go"'
nix build '.#packages.x86_64-linux."ds/dsh-go-relay"'
nix build '.#packages.x86_64-linux."ds/dsh-go-agent-host"'
```

## Preview channel (`ds/dsh-go-prerelease`)

Upstream publishes preview builds as GitHub prereleases tagged
`v<base>-run.<N>` ("DSH Run"). `ds/dsh-go-prerelease` packages the Linux x64
desktop bundle from the newest non-draft prerelease that actually attaches a
`dsh-go-linux-x64-<tag>.tar.gz` asset. It is currently pinned to `v2.2.0-run.2`:

- `v2.3.0-run.1` is a newer prerelease, but it only ships an Android APK.
- Stable `v2.2.0` and `v2.3.0` already ship Linux x64 desktop bundles; they
  belong to the stable `ds/dsh-go` channel, not this preview channel.

The preview bundle keeps upstream's Linux app ID
(`io.github.ccch1mneyyy.dsh_go`) and desktop entry, and reuses the stable
wrapper, install checks, and smoke tests through `mk-dsh-go.nix`. The tarball
unpacks to `dsh-go-linux-x64-2.2.0` (named after the base app version, not the
prerelease tag), which the package sets as `sourceRoot`. Upstream's
`SHA256SUMS` asset only lists the Android APK, so the release asset digest from
the GitHub API is the official checksum for the tarball.

The relay and agent-host remain at 2.2.0. To
select the preview bundle on `x86_64-linux`, override the desktop package
instead of installing both: the two packages share `bin/dsh_go` and the same
desktop entry, so one profile cannot contain both. Because the app ID is the
same, they also share the `~/.local/share/io.github.ccch1mneyyy.dsh_go` app data
and `~/.dsh-go` runtime state; switching channels is not an isolated profile.

```nix
programs.dshGo.package = pkgs.local."ds/dsh-go-prerelease";
```

Build and smoke-test the preview bundle on its own:

```sh
nix build '.#packages.x86_64-linux."ds/dsh-go-prerelease"'
nix build '.#packages.x86_64-linux."ds/dsh-go-prerelease".tests.smoke'
nix build '.#packages.x86_64-linux."ds/dsh-go-prerelease".tests.bundled-node-smoke'
```

<!-- VERIFY: re-check the preview pin when upstream publishes a newer `-run.N` prerelease that actually attaches a Linux x64 tarball, or when upstream fixes the "This computer" DSH Web entry (`dshWebAccessProvider` returns `NoDshWeb` for `HostKind.computer` in v2.2.0, v2.2.0-run.2, and stable v2.3.0). Stable already ships a Linux runner, so a newer preview build is not evidence that the web entry works. -->

## Stable Linux desktop and compatibility output

`ds/dsh-go` uses the newest stable release with a Linux x64 tarball, v2.3.0.
It applies `this-computer-web-auth.patch` to the pinned v2.3.0 source, builds
Flutter AOT offline, and overlays it on the official 2.3.0 runner and native
plugins. The patch adds the local browser entry and first browser pairing.
The separately published `ds/dsh-go-2.3.0` remains the unmodified upstream
bundle for existing consumers; `ds/dsh-go-prerelease` remains independent.
All desktop outputs share the app ID, executable, desktop entry, app data, and
runtime state. Select only one per profile.

Relay and agent host remain at 2.2.0. Pairing and features across these versions
need verification on the target. The Linux tarball's asset digest is
`sha256-mwG/wpVOaMvWedQ/PRVQGEIkvpJkv67rUjg9u2/c9sU=`. Later releases
v2.3.1 and v2.3.2 did not provide a Linux x64 tarball when checked.

<!-- VERIFY: when upstream provides both the local browser entry and first pairing, remove the combined patch and AOT overlay; verify the replacement on a real desktop. -->

## Modules

### `programs.dshGo` (Home Manager)

Installs the desktop launcher, icon, and desktop entry. It is available only on
`x86_64-linux`; enabling it on another system fails the module assertion.
Options:

- `enable` (default `false`).
- `package` (default: the pinned `ds/dsh-go` package).
- `autostart.enable` (default `false`) and `autostart.minimized` (default
  `true`): install `$XDG_CONFIG_HOME/autostart/dsh-go.desktop` pointing at the
  immutable package path. Leave the in-app "launch at sign-in" toggle disabled
  while this is enabled, because the app writes the same file with a hashed
  `/nix/store` path that becomes stale after garbage collection.
- `extraEnv` (default `{}`): extra environment variables for the launcher and
  desktop entry, such as `GDK_BACKEND` or `DSH_GO_GATEWAY_HOST`. `PATH` is
  managed by the package wrapper and ignored here. Do not put secrets here.

### `programs.dshGoAgentHost` (Home Manager, Linux and macOS)

Installs `dsh-go-agents` and, when `service.enable` is true, runs it as a
systemd user service on Linux or a launchd agent on macOS. Options:

- `enable` (default `false`).
- `package` (default: the pinned `ds/dsh-go-agent-host` package).
- `gatewayHost` (default `null`): sets `DSH_GO_GATEWAY_HOST`. `null` keeps
  upstream's default of listening on every interface once a device is paired,
  with UDP discovery on port `47115`; set `"127.0.0.1"` to keep the pairing
  gateway loopback-only.
- `extraPackages` (default `[]`): packages added to the service `PATH` so the
  host can discover agent CLIs such as `claude`, `codex`, `dsh`, and `ssh`.
- `extraEnv` (default `{}`): extra environment variables for the service. Names
  must match `[A-Za-z_][A-Za-z0-9_]*`. `PATH` and `DSH_GO_HOST_SUPERVISED` are
  managed by the module and cannot be overridden. Do not put secrets here.
- `service.enable` (default `true`): set to `false` to install only the
  `dsh-go-agents` CLI without a background service.

The service runs `dsh-go-agents serve --host 127.0.0.1 --port 0` in the user's
home directory. `DSH_GO_HOST_SUPERVISED=1` keeps the startup URL (which embeds
the login token) off stdout and makes an API-requested restart exit `75` so the
service manager restarts it. On Linux the module uses
`systemd.user.services.dsh-go-agent-host`; on macOS it uses
`launchd.agents.dsh-go-agent-host` with `RunAtLoad` and `KeepAlive`.

Both the desktop app and the agent-host service manage
`~/.dsh-go/agents/host.json`, so enabling `programs.dshGo` together with
`programs.dshGoAgentHost.service.enable` fails the module assertion. Installing
only the `dsh-go-agents` CLI (`service.enable = false`) alongside the desktop app
is allowed.

### `services.dshGoRelay` (NixOS)

Runs the zero-knowledge blind WebSocket relay as a hardened systemd service with
`DynamicUser = true`, `ProtectSystem = "strict"`, `ProtectHome = true`,
`PrivateTmp = true`, and `NoNewPrivileges = true`. Options:

- `enable` (default `false`).
- `package` (default: the pinned `ds/dsh-go-relay` package).
- `host` (default `"127.0.0.1"`), `port` (default `8787`), `basePath` (default
  `"/"`, must start with `/` and contain no whitespace, control characters, `?`
  or `#`).
- `heartbeatMs` (default `25000`), `maxStreamsPerHost` (default `64`),
  `maxTotalStreams` (default `1024`).
- `stunUrls` (default `[]`, entries must be `stun:` or `stuns:` URLs),
  `turnUrls` (default `[]`, entries must be `turn:` or `turns:` URLs), and
  `turnTtlSec` (default `3600`, must be between `60` and `86400`).
- `environmentFile` (default `null`): an absolute runtime path string, or a list
  of such strings, passed to systemd as `EnvironmentFile` for credentials. There
  is deliberately no plaintext secret option.
- `openFirewall` (default `false`): open the relay TCP port in the NixOS
  firewall. The unit has no capabilities, so a fixed port below `1024` cannot be
  bound; use a reverse proxy for privileged ports.

The relay is stateless. It has no persistent state directory to clean up; stop
the unit and remove any runtime secret file separately.

## State, secrets, and cleanup

- **Shared host state.** `~/.dsh-go/agents/host.json` is written with mode
  `0600` and holds the local host identity. The desktop app and the agent-host
  service both manage it, hence the mutex assertion. The agent host removes
  `host.json` on a clean `SIGTERM`; the desktop app and paired devices may keep
  other files under `~/.dsh-go/`. Do not manage these runtime files with
  declarative activation; remove `~/.dsh-go` manually when retiring the host
  identity, and unpair devices first if they should not reconnect.
- **Desktop state.** Desktop secrets are stored through the system Secret
  Service (`libsecret`), not in the Nix store. The HM autostart entry is owned by
  Home Manager; disable `programs.dshGo.autostart.enable` (or the module) and
  remove the in-app autostart toggle before deleting the package. `extraEnv` is
  copied into the store, so keep secrets out of it.
- **Agent-host state and pairing.** Runtime state lives in `~/.dsh-go/agents`.
  Relay tokens are configured with `dsh-go-agents relay set`, not in Nix. When
  the service is stopped or the module is disabled, the systemd user unit or
  launchd agent is removed by Home Manager; stop it first and then remove the
  state directory if the host identity should be discarded.
- **Relay credentials.** `environmentFile` values must be absolute runtime path
  strings outside `/nix/store`; path literals and store paths are rejected.
  systemd reads `EnvironmentFile=` after the unit's `Environment=`, so
  assignments in the file override the declarative values. The file must contain
  only `RELAY_TOKEN` and, when TURN is used, `TURN_SECRET`; do not set `HOST`,
  `PORT`, `BASE_PATH`, `HEARTBEAT_MS`, `MAX_STREAMS_PER_HOST`,
  `MAX_TOTAL_STREAMS`, `STUN_URLS`, `TURN_URLS`, or `TURN_TTL_SEC` in it. The
  declarative values are passed through the unit's `Environment=`, and the unit
  does not add `--host`, `--port`, `--base-path`, or `--heartbeat-ms` CLI flags,
  so the file is the only place that could override them at runtime; keep it
  credentials-only. If multiple files are listed, later files override earlier
  ones. The file is read by the systemd manager before service sandboxing, so a
  root-only file (for example from sops-nix) works while `DynamicUser` remains
  enabled. If no file is configured
  and `host` is not loopback, the module warns that the relay accepts
  unauthenticated clients; put a TLS-terminating reverse proxy in front for
  public deployments (`wss://`, with proxy buffering disabled and idle timeout
  larger than several heartbeat intervals).

## Licensing and brand assets

The upstream core is **AGPL-3.0-only**; upstream's `sdk/` and `examples/` are
MIT, and third-party components have their own notices in
`THIRD_PARTY_NOTICES.md`. Relay and agent host use the v2.2.0 source. The
default desktop combines a locally modified v2.3.0 AOT build with the official
binary bundle; the compatibility and preview outputs use upstream bundles.

Brand and mascot assets are a separate case. Upstream's
[ASSETS.md](https://github.com/ccch1mneyyy/dsh-Go/blob/v2.2.0/ASSETS.md) (unchanged
in `v2.3.0`) excludes
the DSH Go name, logo, Deepy/Whale girl mascots, and related artwork from
AGPL-3.0; those assets remain all rights reserved by ccch1mneyyy (DSH-TUI).
Upstream allows using them to build, test, and run the project and asks anyone
republishing a modified or derivative build to use their own name and assets.
The default package modifies the application without renaming or rebranding it;
this repository does not grant a general right to redistribute brand assets. Downstream repackagers and fork authors must review upstream's terms
before republishing the bundle or shipping a fork; do not assume the bundle as a
whole is redistributable under AGPL-3.0 alone.

## Automated updates

The scheduled update workflow skips `ds/dsh-go`, `ds/dsh-go-2.3.0`,
`ds/dsh-go-prerelease`, `ds/dsh-go-relay`, and `ds/dsh-go-agent-host`.
Generic `nix-update` can select prereleases or Android-only releases and cannot
maintain the combined patch, offline Flutter inputs, and Linux asset together.
Review updates manually, including release assets, source and dependency hashes,
patch applicability, native plugin compatibility, and cross-version pairing.
Retain the compatibility output for existing consumers.

To bump the preview channel manually:

1. Pick the newest non-draft prerelease matching `v<X.Y.Z>-run.<N>` that has an
   uploaded `dsh-go-linux-x64-<tag>.tar.gz` asset; skip stable tags and
   prereleases that only attach Android assets (for example `v2.3.0-run.1`).
1. Set `version` to the tag without the leading `v`, `hash` to the SRI form of
   the release asset's `digest`, and `sourceRoot` to the directory the tarball
   unpacks to (currently `dsh-go-linux-x64-2.2.0`, named after the base app
   version) in `pkgs/by-name/ds/dsh-go-prerelease/package.nix`.
1. Confirm the bundle still uses the `io.github.ccch1mneyyy.dsh_go` app ID and
   desktop entry, then run the checks below.

`tests/test_update_packages.py` covers the skip rules for the default, compatibility output, relay, agent host,
and preview channel with the workflow fixture.

## Checks

`nix flake check` runs the module evaluation and package checks for the current
system:

- `checks.<system>.module-eval`: evaluates the three modules on the supported
  systems, covering disabled defaults, enabled activation derivations, default
  aggregation, package overrides (including the optional desktop channels), the
  desktop/agent-host mutex, CLI-only coexistence, relay `environmentFile`
  store-path rejection, invalid relay inputs, and the package set (the desktop
  packages, including the compatibility output and preview, are present only on
  `x86_64-linux`).
- `checks.x86_64-linux.dsh-go-smoke`, `dsh-go-bundled-node-smoke`,
  `dsh-go-2.3.0-smoke`, `dsh-go-2.3.0-bundled-node-smoke`,
  `dsh-go-prerelease-smoke`, and `dsh-go-prerelease-bundled-node-smoke`: verify
  the default, compatibility, and preview desktop bundle layouts, Node runtime
  selection, desktop entry/icon, wrapper `PATH`/`XDG_DATA_DIRS`, and `ldd`
  resolution without launching the GUI.
- `checks.<system>.dsh-go-relay-smoke`: starts the relay on loopback with an
  ephemeral port, checks `healthz` and the base-path 404, and verifies clean
  `SIGTERM` shutdown.
- `checks.<system>.dsh-go-agent-host`: reuses the package build and its
  `dsh-go-agents --version` installCheck.

```sh
nix flake check path:. --print-build-logs
for system in x86_64-linux aarch64-linux aarch64-darwin; do
  nix eval "path:.#checks.$system.module-eval.drvPath" --raw
done
python3 -I tests/test_update_packages.py
```

## Verification boundary

Automated checks build and run the packages on `x86_64-linux`. The module
evaluation and `module-eval.drvPath` are checked on `x86_64-linux`,
`aarch64-linux`, and `aarch64-darwin`, but `aarch64-*` packages are not built
here. The following need a real target machine:

- Launching the desktop GUI, checking the tray icon under the target desktop,
  Secret Service storage, and Android/LAN/relay pairing on `minos`. This applies
  to the stable `ds/dsh-go` bundle, the `ds/dsh-go-2.3.0` compatibility output, and the
  preview `ds/dsh-go-prerelease` bundle; none of the desktop bundles is launched
  by an automated check. The default also needs a mixed-version check against
  the `2.2.0` relay and agent host.
- Activating the real `systemd.user.services.dsh-go-agent-host` unit and
  `launchd.agents.dsh-go-agent-host` agent, confirming the host CLI discovers
  `dsh`, `claude`, `codex`, and `ssh` from the configured `PATH`, and checking
  that Linux `extraEnv` values containing spaces, quotes, backslashes, or `%`
  arrive intact.
- Starting `dsh-go-relay.service` on a NixOS host and confirming a root-only
  `EnvironmentFile` is read by the manager while `DynamicUser` is active, and
  that a TLS reverse proxy forwards WebSocket upgrades and idle connections.

<!-- VERIFY: start dsh-go-relay.service with a root-only EnvironmentFile on a NixOS host and confirm DynamicUser can read it and logs never print RELAY_TOKEN or TURN_SECRET. -->

<!-- VERIFY: activate dsh-go-agent-host on Linux and macOS and confirm host.json ownership, gateway binding, and clean SIGTERM/launchd restart behavior. -->

<!-- VERIFY: launch the desktop app on x86_64-linux under the target desktop and verify tray, Secret Service, and pairing. -->

<!-- VERIFY: re-check the preview channel pin when a newer `-run.N` release attaches a Linux x64 tarball, or when the upstream "This computer" DSH Web entry is fixed; stable already ships a Linux runner, and v2.2.0-run.2 still has the `dshWebAccessProvider` limitation. -->
