{
  description = "A simple NixOS flake";

  inputs = {
    # NixOS official package source, using the nixos-25.05 branch here
    nixpkgs.url = "github:NixOS/nixpkgs/nixos-unstable";
    home-manager = {
      url = "github:nix-community/home-manager/master";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    hyprland.url = "github:hyprwm/hyprland?ref=v0.57.2";
    rose-pine-hyprcursor = {
      url = "github:ndom91/rose-pine-hyprcursor";
      inputs.nixpkgs.follows = "nixpkgs";
      inputs.hyprlang.follows = "hyprland/hyprlang";
    };
    nix-colors.url = "github:misterio77/nix-colors";
    helium = {
      url = "github:amaanq/helium-flake";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    wallpapers.url = "github:johndikeman/wallpapers";
    godot = {
      url = "github:johndikeman/godot-overlay";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    # dude2 desktop/android client. tracks the desktop PR branch until it
    # merges into dude2; after that switch the ref to `dude2`.
    dude = {
      url = "github:johndikeman/dude?ref=feat/dude2-desktop";
      inputs.nixpkgs.follows = "nixpkgs";
      inputs.home-manager.follows = "home-manager";
    };
  };

  outputs =
    {
      self,
      nixpkgs,
      home-manager,
      rose-pine-hyprcursor,
      helium,
      godot,
      ...
    }@inputs:
    {
      nixosConfigurations.nixos-lappie = nixpkgs.lib.nixosSystem rec {
        system = "x86_64-linux";
        specialArgs = {
          inherit inputs;
          rose-pine-hyprcursor = rose-pine-hyprcursor.packages.${system}.default;
          helium = inputs.helium.packages.${system}.default;
          xdg-desktop-portal-hyprland = inputs.hyprland.inputs.xdph;
          godot = inputs.godot.packages.${system}.default;
        };
        modules = [
          # Import the previous configuration.nix we used,
          # so the old configuration file still takes effect
          ./configuration.nix
          home-manager.nixosModules.home-manager
          {
            home-manager.useGlobalPkgs = true;
            home-manager.useUserPackages = true;
            home-manager.extraSpecialArgs = {
              inherit inputs;
            };

            home-manager.users.john = {
              imports = [ ./home.nix ];
            };
          }
        ];
      };
    };
}
