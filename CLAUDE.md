# Undertone — Subsonic player

Flutter client for Subsonic/OpenSubsonic servers (Navidrome, Gonic,
Airsonic-Advanced, LMS). Targets: Android first, Linux desktop and web for
fast iteration. iOS cannot be built from this machine.

## Design

The reference is the Claude Design canvas "Subsonic player"
(https://claude.ai/artifact/H9gnDhTW5txP8GtALVnePP), artboard
`project/Main.dc.html`: an interactive mobile prototype. Read it through the
`claude-artifacts` MCP tools (`list_files`, then `read_file`) before building
or restyling a screen; do not work from memory of it. The canvas is a
prototype: its sample data and "Prototype controls" panel are not features.

## Toolchain

Everything comes from the flake devShell, loaded by direnv: `flutter`, `dart`,
JDK, Android SDK/NDK/emulator. Call the binaries bare. Nothing is installed
imperatively (no `sdkmanager`, no `flutter upgrade`): versions change by
editing `flake.nix`, whose Android versions must match what the pinned Flutter
expects.

The flake also exports the Linux desktop app (`nix build`), an overlay and
`programs.subsonic-player` modules for NixOS and home-manager (`nix/`).
`nix flake check` builds the package and checks formatting.

`pubspec.yaml` pins the exact Flutter version: GitHub CI runs without Nix and
installs that version, so it must stay equal to the one in `flake.lock`'s
nixpkgs. Bump both together.

## Working on Dart code

- Prefer the Dart MCP server (plugin `dart-and-flutter`) over the shell for
  analysis, symbol lookup, pub.dev search, running tests and hot reload of a
  running app. There is no Dart LSP plugin here; the MCP server is the
  analyzer front end.
- Before calling work done: `task format` (treefmt: Dart and Nix), then
  `task check` (format check, analyze, tests; the same gate CI runs). `task`
  alone lists the other tasks.
- Check UI changes in a running app (Linux desktop or web is the quick loop),
  not only through tests.
