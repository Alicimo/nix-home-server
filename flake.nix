{
  description = "NixOS configuration for tiefenbacher";

  inputs = {
    nixpkgs.url = "github:NixOS/nixpkgs/nixos-26.11";
    nixpkgs-unstable.url = "github:NixOS/nixpkgs/nixos-unstable";
    hermes.url = "github:NousResearch/hermes-agent";
    learnr.url = "github:Alicimo/learnr";
    navidrome-couch-2-5k = {
      url = "github:Alicimo/Navidrome-Couch-2-5k";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    train-timetable = {
      url = "github:Alicimo/train_timetable";
      inputs.nixpkgs.follows = "nixpkgs";
    };
  };

  outputs = { nixpkgs, ... }@inputs:
    let
      system = "x86_64-linux";
    in {
      nixosConfigurations.tiefenbacher = nixpkgs.lib.nixosSystem {
        inherit system;
        specialArgs = { inherit inputs; };
        modules = [
          inputs.learnr.nixosModules.default
          ./configuration.nix
        ];
      };
    };
}
