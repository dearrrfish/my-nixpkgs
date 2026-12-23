# dsh-go

Linux x64 desktop bundle for [DSH Go](https://github.com/ccch1mneyyy/dsh-Go).

`package.nix` is the stable channel (`v2.2.0`) wrapper around the shared
`mk-dsh-go.nix` builder. The optional stable candidate
[`../dsh-go-2.3.0`](../dsh-go-2.3.0/package.nix) packages the `v2.3.0` Linux
bundle while the version-locked trio stays at `v2.2.0`; the preview channel
[`../dsh-go-prerelease`](../dsh-go-prerelease/package.nix) packages
`v2.2.0-run.2`. Both reuse the same builder, wrapper, install checks, and smoke
tests with their own `version`, `hash`, and `sourceRoot`. See
[docs/dsh-go.md](../../../../docs/dsh-go.md) for the channel selection rules
and update procedures.

## Archived source patch

`this-computer-web-auth.patch` combines the local web-entry and browser sign-in
changes against upstream v2.3.0 commit `6887ed0eb319a85e6316b33834aa3fe3e88939b0`.
SHA-256: `5d58294974ab4933c38de694288513139ae533e3ed135942b45f615227d7226b`.
The published desktop outputs do not apply this patch. The experimental
`patched-experiment.nix` builds patched AOT code offline and combines it with
upstream's 2.3.0 runner and native plugins. It is not selected by any module.

<!-- VERIFY: test the experimental bundle's browser sign-in and native plugins end to end before using it as the default. -->

## Packaging notes

- Upstream's `v2.2.0` tag predates Linux desktop support. The GTK3 runner, tray,
  XDG autostart, and tarball packaging were added in commit
  `48b1b70677da461f33e3f7ca9c9f83266a0694b9` (PR #4125), and the release assets
  were uploaded after the tag. This package fetches that published portable
  bundle and keeps its layout intact under `$out/libexec/dsh-go/`.
- The core protocol is AGPL-3.0-only. Brand and mascot assets in the bundle are
  excluded from AGPL-3.0 by upstream's
  [ASSETS.md](https://github.com/ccch1mneyyy/dsh-Go/blob/v2.2.0/ASSETS.md) and
  remain all rights reserved. Upstream allows using them to build, test, and run
  the project and asks modified or derivative republishers to use their own name
  and assets; it does not grant a general right to republish the brand assets.
  This package installs the unmodified upstream bundle for local use without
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
