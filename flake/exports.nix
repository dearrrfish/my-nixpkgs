{ inputs, ... }:
{
  flake = {
    homeManagerModules = {
      default = ../modules/home-manager;
      askhumanDarwin = import ../modules/home-manager/askhuman-darwin.nix { inherit (inputs) self; };
      dshGo = ../modules/home-manager/dsh-go.nix;
      dshGoAgentHost = ../modules/home-manager/dsh-go-agent-host.nix;
    };
    nixosModules = {
      default = ../modules/nixos;
      dshGoRelay = ../modules/nixos/dsh-go-relay.nix;
    };
  };
}
