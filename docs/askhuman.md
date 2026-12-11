# AskHuman (`as/askhuman`)

`pkgs/by-name/as/askhuman/package.nix` installs the stable Apple Silicon release
binary of [AskHuman](https://github.com/Naituw/AskHuman) as `bin/AskHuman`.

```sh
nix build '.#packages.aarch64-darwin."as/askhuman"'
nix run '.#packages.aarch64-darwin."as/askhuman"' -- --version
```

The package exists on **aarch64-darwin** only. Linux keeps using the upstream
`AskHuman` flake; see [Migration and rollback](migration.md). On other systems
the package file evaluates to `null`, which the by-name flattener drops, so the
Linux package and overlay interfaces do not change.

## Source

- Release tag `v0.20.1` (commit `ac4eb1e7cf7ac295a8236da014fce56a41ba9921`),
  asset `AskHuman-aarch64-apple-darwin-v0.20.1.tar.gz`, SHA-256
  `24a98b821450f17d69db6f167329835b65d760463fbab50b4a773965c94910f9`.
- The archive contains a single Mach-O arm64 executable named `AskHuman`.
- `dontStrip = true` preserves the release's Developer ID signature
  (`com.naituw.humaninloop`, Team `DMJXDB9H6Q`). The Darwin fixup hook re-signs
  unsigned or invalid binaries ad hoc, which would discard that identity.

Upstream's `v0.20.1` release tag has no `flake.nix` or `nix/` directory; the Nix
packaging exists only on the current upstream `main`, and that flake declares
`x86_64-linux` with Linux desktop dependencies.

## Home Manager and lifecycle

Import the Apple Silicon module in the user's Home Manager configuration.

```nix
{
  imports = [ inputs.my-nixpkgs.homeManagerModules.askhumanDarwin ];
  programs.askhumanDarwin.enable = true;
}
```

The module installs AskHuman. The first request starts its per-user daemon on
demand in the GUI launchd domain. `AskHuman daemon start`, `status`, `stop` and
`restart` control the daemon. AskHuman owns its generated
`~/.askhuman/daemon-launchd.plist` and its popup host. To retire an active
instance, run `AskHuman daemon stop` before removing the package.

Linux Home Manager configurations use the upstream AskHuman module, which
manages the service through `systemd.user`.

The `v0.20.1` SessionStart hook was verified with Codex CLI `0.174.0` on Apple
Silicon. For an isolated test, set `HOME` and `ASKHUMAN_HOME` to disposable
directories and set `CODEX_HOME` to `$HOME/.codex` before configuring the CLI
integration. Use physical paths from `pwd -P`. With `/tmp` on macOS, AskHuman
can write a trust entry under `/tmp` while Codex looks it up under
`/private/tmp`, leaving the hook untrusted. To exercise `codex exec` in the
fixture, enable delegated runs there with `AskHuman agents delegated codex on`.
