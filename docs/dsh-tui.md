# dsh-tui (`ds/dsh-tui` and `ds/dsh-TUI-git`)

`ds/dsh-tui` packages the npm release and `ds/dsh-TUI-git` builds the upstream
checkout. Both install the same delegating launcher (`dsh-tui` and `dst`). On
first launch the launcher bootstraps the `dsh-tui` DSH profile with
`dsh plugin --profile dsh-tui add @deepseek-harness-tui/dsh-tui@<version>`, then
runs the profile's copy. DSH profiles are ordinary pnpm projects under
`$DSH_HOME/profiles/dsh-tui` and are always writable user state.

## Linking the Nix package into a profile

The Nix store is read-only, but a DSH profile is a pnpm project. A profile can
run the Nix-built TUI by replacing its dependency with
`link:<package>/lib/dsh-tui` and pointing the profile's `node_modules` entry at
the same path. After rewriting `package.json`, the profile's `pnpm-lock.yaml`
must be reconciled in the same transaction:

```sh
cd "$DSH_HOME/profiles/dsh-tui"
pnpm install --lockfile-only --no-frozen-lockfile --offline --ignore-scripts
```

The reconciliation is required. A lockfile that still contains the registry
snapshot of `@deepseek-harness-tui/dsh-tui` makes the next plugin operation
resolve that snapshot and materialize its dependency closure inside the linked
package. The link resolves into the read-only store, so `pnpm add`/`remove`
fails with `EROFS` (for example while creating
`.../dsh-tui/node_modules/wrap-ansi_tmp_*`). Once the lockfile records the
link, pnpm treats it as a local path and writes only inside the profile.

This mode keeps the package declarative: the store path is the source of truth,
no copy is made, and rebuilds can re-apply the link. The tradeoff is that
`/update` and `dsh-tui update` cannot replace the read-only package; update the
Nix package and rebuild instead.

If writable self-updates are more important than the declarative pin, copy the
package into a user-writable runtime directory (the `dsh-runtime` scheme used
for the DSH core) and link the profile there. A full copy of the source build is
about 1.1 GB per generation; reflink copies on btrfs share extents, other
filesystems duplicate them.

## Verification

Use a disposable profile for plugin operations; never test against the live
`$DSH_HOME` profile. A successful run removes and re-adds an ordinary plugin
without writing into the store:

```sh
export DSH_HOME=$(mktemp -d)/dsh
# Let the launcher bootstrap the profile, or copy an existing profile fixture.
pnpm --dir "$DSH_HOME/profiles/dsh-tui" remove <plugin>
pnpm --dir "$DSH_HOME/profiles/dsh-tui" add <plugin>
dsh --profile dsh-tui --dump-config >/dev/null
```

Consumer integration tests should also launch the launcher from the linked
profile and exercise `dsh-tui update` where that mode is supported.
