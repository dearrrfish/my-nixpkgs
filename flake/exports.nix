{ inputs, ... }:
{
  flake = {
    homeManagerModules = {
      default = ../modules/home-manager;
      askhumanDarwin = import ../modules/home-manager/askhuman-darwin.nix { inherit (inputs) self; };
    };
    nixosModules.default = ../modules/nixos;
  };
}
