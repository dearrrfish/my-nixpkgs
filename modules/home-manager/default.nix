# Aggregation root reserved for reusable Home Manager modules.
{
  imports = [
    ./dsh-go.nix
    ./dsh-go-agent-host.nix
  ];
}
