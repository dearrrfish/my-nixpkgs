# DSH Go Linux x64 desktop bundle, stable channel.
#
# Pinned to the stable upstream release v2.2.0. The Linux x64 tarball is a
# separately published asset built after the v2.2.0 tag; see mk-dsh-go.nix for
# the shared packaging rationale and docs/dsh-go.md for the optional preview and
# stable 2.3.0 candidate channels. The default trio stays at v2.2.0 until the
# relay and agent-host pins are verified and bumped together.
#
# useSystemNode (default true) replaces data/node/node with a symlink to
# Nixpkgs' nodejs_22. Override it to false to keep and autoPatchelf the bundled
# Node 22.24.0 binary instead.
{
  callPackage,
  useSystemNode ? true,
}:
callPackage ./mk-dsh-go.nix {
  pname = "dsh-go";
  version = "2.2.0";
  hash = "sha256-DfmMkKQXge9U+ec4DiVYj4YrBNtNS/kV+pA+mm/6Nes=";
  description = "DSH Go Linux x64 desktop companion for the DeepSeek Harness";
  inherit useSystemNode;
}
