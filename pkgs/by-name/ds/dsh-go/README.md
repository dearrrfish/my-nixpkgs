# dsh-go

Linux x64 desktop bundle for [DSH Go](https://github.com/ccch1mneyyy/dsh-Go).

`package.nix` builds patched v2.3.0 Flutter AOT offline and overlays it on
the official Linux runner and plugins. The combined local web-entry and first
browser pairing patch targets upstream commit `6887ed0eb319a85e6316b33834aa3fe3e88939b0`
(SHA-256 `5d58294974ab4933c38de694288513139ae533e3ed135942b45f615227d7226b`).
The unmodified [`../dsh-go-2.3.0`](../dsh-go-2.3.0/package.nix) output remains
available, as does the independent preview. See [docs/dsh-go.md](../../../../docs/dsh-go.md).

<!-- VERIFY: remove the combined patch and AOT overlay when upstream supplies the local browser entry and first pairing; verify real desktop behavior. -->

## Packaging notes

- The core protocol is AGPL-3.0-only. Brand and mascot assets in the bundle are
  excluded from AGPL-3.0 by upstream's
  [ASSETS.md](https://github.com/ccch1mneyyy/dsh-Go/blob/v2.2.0/ASSETS.md) and
  remain all rights reserved. Upstream allows using them to build, test, and run
  the project and asks modified or derivative republishers to use their own name
  and assets; it does not grant a general right to republish the brand assets.
  This package modifies the upstream bundle for local use without
  renaming or rebranding it. Do not treat the bundle as redistributable under
  AGPL-3.0 alone; review upstream's terms before republishing or shipping a
  fork.
- `useSystemNode` (default `true`) symlinks `data/node/node` to Nixpkgs'
  `nodejs_22` (`22.23.3`). Override it to `false` to keep and autoPatchelf the
  bundled Node `22.24.0` binary instead.
- `libdartjni.so` links `libjvm.so`; `jdk17_headless` supplies it from
  `lib/openjdk/lib/server`, which is added to `autoPatchelfHook`'s search path.
- `autoPatchelfFlags` preserves upstream `$ORIGIN` RUNPATH entries and relativizes
  bundled-library paths, so the bundle stays relocatable.

## Smoke tests

```sh
nix build '.#packages.x86_64-linux."ds/dsh-go".tests.smoke'
nix build '.#packages.x86_64-linux."ds/dsh-go".tests.bundled-node-smoke'
```

The smoke tests check the bundle files, the Node version and controlled symlink,
the desktop entry and icon, wrapper `PATH`/`XDG_DATA_DIRS` handling, and `ldd`
resolution for every dynamic ELF except the statically linked Dart AOT
`libapp.so`. They never launch the GUI.
