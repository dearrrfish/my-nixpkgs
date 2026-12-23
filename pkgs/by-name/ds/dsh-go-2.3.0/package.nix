# Compatibility output: unmodified upstream v2.3.0 Linux bundle. Existing
# consumers may continue to select this independently of the patched default.
{
  callPackage,
  useSystemNode ? true,
}:
callPackage ../dsh-go/mk-dsh-go.nix {
  pname = "dsh-go";
  version = "2.3.0";
  hash = "sha256-mwG/wpVOaMvWedQ/PRVQGEIkvpJkv67rUjg9u2/c9sU=";
  description = "DSH Go Linux x64 desktop companion (unmodified stable 2.3.0) for the DeepSeek Harness";
  inherit useSystemNode;
}
