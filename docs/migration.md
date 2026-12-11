# Migration and recovery

## Repository layout

Internal flake-parts files moved from `modules/` to `flake/`. Replace private
imports of those old infrastructure paths if you used them. Public package
names, the overlay and `pkgs.local` remain unchanged.

Prefer the public `homeManagerModules` and `nixosModules` outputs over private
paths.

## AskHuman moved to the upstream AskHuman flake

The Linux `as/askhuman` package and `homeManagerModules.askhuman` module have
moved to the upstream `AskHuman` repository flake:

- Replace `inputs.my-nixpkgs.homeManagerModules.askhuman` with
  `inputs.askhuman.homeManagerModules.askhuman` (or
  `inputs.askhuman.homeManagerModules.default`).
- Replace `pkgs.local."as/askhuman"` / `pkgs.inputs.my-nixpkgs.as.askhuman` with
  `inputs.askhuman.packages.${pkgs.stdenv.hostPlatform.system}.default` (or omit
  `programs.askhuman.package` to use the module's default package).

On `aarch64-darwin` this flake still exposes `as/askhuman` as the pinned
upstream release binary, because the upstream flake and its Home Manager module
are Linux-only; see [AskHuman](askhuman.md). That package has no Home Manager
module here, and the Linux output remains absent.

During activation, the upstream AskHuman Home Manager module automatically
migrates existing settings ledgers from
`$XDG_STATE_HOME/my-nixpkgs/askhuman/managed-settings.json` to
`$XDG_STATE_HOME/askhuman/hm/managed-settings.json` when the new ledger does not
yet exist.

## Magpie moved to the upstream `magpie-releases` flake

The `ma/magpie` package has moved to the official
[`yetone/magpie-releases`](https://github.com/yetone/magpie-releases) flake:

- Add `inputs.magpie.url = "github:yetone/magpie-releases";` (optionally with
  `inputs.nixpkgs.follows = "nixpkgs";`).
- Replace `pkgs.local."ma/magpie"` / `pkgs.inputs.my-nixpkgs.ma.magpie` with
  `inputs.magpie.packages.${pkgs.stdenv.hostPlatform.system}.default` (or
  `magpie-cli` for the terminal-only build, or use
  `inputs.magpie.overlays.default`).
