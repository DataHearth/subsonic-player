{
  description = "Subsonic player: a Flutter client for Subsonic/OpenSubsonic music servers";

  inputs = {
    nixpkgs.url = "github:NixOS/nixpkgs/nixos-unstable";
    flake-parts = {
      url = "github:hercules-ci/flake-parts";
      inputs.nixpkgs-lib.follows = "nixpkgs";
    };
    devshell = {
      url = "github:numtide/devshell";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    treefmt-nix = {
      url = "github:numtide/treefmt-nix";
      inputs.nixpkgs.follows = "nixpkgs";
    };
  };

  outputs =
    inputs@{ self, flake-parts, ... }:
    flake-parts.lib.mkFlake { inherit inputs; } {
      imports = [
        inputs.devshell.flakeModule
        inputs.treefmt-nix.flakeModule
      ];

      # ponytail: x86_64 only, the emulator image is x86_64 and so is this machine.
      systems = [ "x86_64-linux" ];

      flake = {
        overlays.default = final: _prev: {
          subsonic-player = final.callPackage ./nix/package.nix { };
        };

        nixosModules.default = import ./nix/module.nix self [
          "environment"
          "systemPackages"
        ];
        homeManagerModules.default = import ./nix/module.nix self [
          "home"
          "packages"
        ];
      };

      perSystem =
        { pkgs, system, ... }:
        {
          _module.args.pkgs = import inputs.nixpkgs {
            inherit system;
            overlays = [ self.overlays.default ];
            config = {
              allowUnfree = true;
              android_sdk.accept_license = true;
            };
          };

          packages.default = pkgs.subsonic-player;
          checks.package = pkgs.subsonic-player;

          imports = [ ./nix/devshell.nix ];

          treefmt = import ./nix/treefmt.nix;
        };
    };
}
