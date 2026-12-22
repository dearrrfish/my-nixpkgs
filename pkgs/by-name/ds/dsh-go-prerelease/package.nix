# DSH Go Linux x64 desktop bundle, preview channel (`DSH Run`).
#
# Upstream publishes preview builds as GitHub prereleases tagged
# `v<base>-run.<N>`. Only some of them ship a Linux desktop bundle, and the
# unpacked directory is named after the base app version rather than the
# prerelease tag, so `sourceRoot` is set explicitly below.
#
# Pinned release: v2.2.0-run.2 (tag commit
# 9e3c1e2ef990824d5272cf49e04a2ae84faefa9b), the newest non-draft prerelease
# that has an uploaded `dsh-go-linux-x64-2.2.0-run.2.tar.gz` asset. v2.3.0-run.1
# is newer but Android-only (APK only), and stable v2.3.0 belongs to the stable
# `ds/dsh-go` channel, so neither is selected here.
#
# Selection rule when re-pinning: choose the newest non-draft prerelease whose
# tag matches `v<X.Y.Z>-run.<N>` and whose GitHub release contains an uploaded
# `dsh-go-linux-x64-<tag>.tar.gz` asset with a SHA-256 digest. The release asset
# digest is the official checksum for this tarball; upstream's SHA256SUMS asset
# only lists the Android APK. The bundle keeps upstream's Linux app ID
# (`io.github.ccch1mneyyy.dsh_go`) and desktop entry, and shares the wrapper,
# install checks, and smoke tests with `ds/dsh-go` through mk-dsh-go.nix.
#
# VERIFY: re-check this pin when upstream publishes a newer `-run.N` release
# that actually attaches a Linux x64 tarball, or when the web-entry defect is
# fixed. Stable v2.2.0 and v2.3.0 already ship a Linux runner, so having a
# runner is not a reason to prefer this preview channel; v2.2.0-run.2 still
# carries the upstream `dshWebAccessProvider` limitation where "This computer"
# returns NoDshWeb, and a newer build is not evidence that entry works.
{
  callPackage,
  useSystemNode ? true,
}:
callPackage ../dsh-go/mk-dsh-go.nix {
  pname = "dsh-go-prerelease";
  version = "2.2.0-run.2";
  hash = "sha256-qrmaRKAHwNKbhAViGZQoK//p/rHYJC5bRD8rI0MFsT4=";
  sourceRoot = "dsh-go-linux-x64-2.2.0";
  description = "DSH Go Linux x64 desktop companion preview channel for the DeepSeek Harness";
  inherit useSystemNode;
}
