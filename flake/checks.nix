{ inputs, lib, ... }:
{
  perSystem =
    {
      pkgs,
      system,
      ...
    }:
    let
      packages = inputs.self.packages.${system};
    in
    {
      checks = {
        module-eval = import ../tests/module-eval.nix { inherit inputs pkgs system; };
        dsh-go-relay-smoke = packages."ds/dsh-go-relay".tests.smoke;
        # The agent-host package runs its own `dsh-go-agents --version`
        # installCheck, so reuse the package build instead of duplicating it.
        dsh-go-agent-host = packages."ds/dsh-go-agent-host";
      }
      // lib.optionalAttrs (system == "x86_64-linux") {
        # The desktop bundles are published for Linux x64 only.
        dsh-go-smoke = packages."ds/dsh-go".tests.smoke;
        dsh-go-bundled-node-smoke = packages."ds/dsh-go".tests.bundled-node-smoke;
        "dsh-go-2.3.0-smoke" = packages."ds/dsh-go-2.3.0".tests.smoke;
        "dsh-go-2.3.0-bundled-node-smoke" = packages."ds/dsh-go-2.3.0".tests.bundled-node-smoke;
        dsh-go-prerelease-smoke = packages."ds/dsh-go-prerelease".tests.smoke;
        dsh-go-prerelease-bundled-node-smoke = packages."ds/dsh-go-prerelease".tests.bundled-node-smoke;
      };
    };
}
