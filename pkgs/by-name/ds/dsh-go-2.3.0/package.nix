# DSH Go Linux x64 desktop bundle, stable 2.3.0 candidate.
#
# The default stable trio (`ds/dsh-go`, `ds/dsh-go-relay`, and
# `ds/dsh-go-agent-host`) is version-locked at v2.2.0: relay and agent-host pin
# the source tag, and the desktop bundle is a separately published asset. The
# host packages are not bumped to v2.3.0 yet, so this opt-in output packages the
# published v2.3.0 Linux x64 desktop bundle without changing the defaults. A
# consumer can select it explicitly through `programs.dshGo.package`; see
# docs/dsh-go.md for the selection rule and the version-lock tradeoff.
#
# Upstream's v2.3.0 release attaches `dsh-go-linux-x64-2.3.0.tar.gz` with a
# release asset digest; the SHA256SUMS asset only lists the mobile and other
# desktop installers. The tarball unpacks to `dsh-go-linux-x64-2.3.0`, keeps the
# `io.github.ccch1mneyyy.dsh_go` app ID, and bundles Node 22.24.0. The newer
# v2.3.1 release is Android-only (APK and delta), so v2.3.0 remains the newest
# stable release with a Linux x64 desktop tarball.
#
# VERIFY: promote this to `ds/dsh-go` (and retire this output) after
# `ds/dsh-go-relay` and `ds/dsh-go-agent-host` are verified and bumped to the
# same release; re-check the pin when upstream publishes a newer stable release
# that actually attaches a Linux x64 tarball.
{
  callPackage,
  useSystemNode ? true,
}:
callPackage ../dsh-go/mk-dsh-go.nix {
  pname = "dsh-go";
  version = "2.3.0";
  hash = "sha256-mwG/wpVOaMvWedQ/PRVQGEIkvpJkv67rUjg9u2/c9sU=";
  description = "DSH Go Linux x64 desktop companion (stable 2.3.0 candidate) for the DeepSeek Harness";
  inherit useSystemNode;
}
