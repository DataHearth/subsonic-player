{
  lib,
  flutter,
  makeDesktopItem,
  copyDesktopItems,
}:
flutter.buildFlutterApplication {
  pname = "subsonic-player";
  version = lib.head (builtins.match ".*\nversion: ([0-9.]+).*" (builtins.readFile ../pubspec.yaml));

  src = lib.fileset.toSource {
    root = ../.;
    fileset = lib.fileset.unions [
      ../lib
      ../assets
      ../linux
      ../pubspec.yaml
      ../pubspec.lock
      ../analysis_options.yaml
    ];
  };

  autoPubspecLock = ../pubspec.lock;

  nativeBuildInputs = [ copyDesktopItems ];

  desktopItems = [
    (makeDesktopItem {
      # Same as APPLICATION_ID in linux/CMakeLists.txt, which is how the
      # compositor ties the window to this entry.
      name = "io.github.datahearth.undertone";
      desktopName = "Subsonic Player";
      exec = "subsonic_player";
      categories = [
        "AudioVideo"
        "Audio"
        "Player"
      ];
    })
  ];

  meta = {
    description = "Flutter client for Subsonic/OpenSubsonic music servers";
    mainProgram = "subsonic_player";
    platforms = lib.platforms.linux;
  };
}
