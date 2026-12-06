{ pkgs, ... }:
{
  projectRootFile = "flake.nix";
  programs.nixfmt.enable = true;
  programs.dart-format = {
    enable = true;
    # Flutter's own dart, so treefmt and `dart format` in CI agree.
    package = pkgs.flutter.dart;
  };
}
