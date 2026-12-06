# ponytail: one module for NixOS and home-manager, which differ only in where
# the package goes (`installPath`). Split into two files once either grows
# options of its own (settings, a service).
self: installPath:
{
  config,
  lib,
  pkgs,
  ...
}:
let
  cfg = config.programs.subsonic-player;
in
{
  options.programs.subsonic-player = {
    enable = lib.mkEnableOption "Subsonic Player, a client for Subsonic/OpenSubsonic music servers";

    package = lib.mkOption {
      type = lib.types.package;
      default = self.packages.${pkgs.stdenv.hostPlatform.system}.default;
      defaultText = lib.literalExpression "subsonic-player.packages.\${pkgs.stdenv.hostPlatform.system}.default";
      description = "The Subsonic Player package.";
    };
  };

  config = lib.mkIf cfg.enable (lib.setAttrByPath installPath [ cfg.package ]);
}
