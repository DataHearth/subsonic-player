{ pkgs, config, ... }:
let
  # Must match what Flutter's Gradle plugin and AGP ask for: the SDK lives
  # in the read-only store, so anything Gradle finds missing it tries to
  # download and fails. Re-check on every Flutter bump
  # (packages/flutter_tools/gradle/src/main/kotlin/FlutterExtension.kt).
  platformVersion = "36";
  buildToolsVersion = "36.0.0";
  ndkVersion = "28.2.13676358";

  android = pkgs.androidenv.composeAndroidPackages {
    platformVersions = [
      platformVersion
      # just_audio and audio_session hardcode compileSdk = 35 instead of
      # following Flutter's; drop this once they no longer do.
      "35"
    ];
    buildToolsVersions = [ buildToolsVersion ];
    # package:jni (pulled by shared_preferences_android) builds native code
    # with the SDK's CMake, at the version AGP defaults to.
    includeCmake = true;
    cmakeVersions = [ "3.22.1" ];
    includeNDK = true;
    ndkVersions = [ ndkVersion ];
    includeEmulator = true;
    includeSystemImages = true;
    systemImageTypes = [ "google_apis" ];
    abiVersions = [ "x86_64" ];
  };
  sdk = "${android.androidsdk}/libexec/android-sdk";
in
{
  devshells.default = {
    devshell = {
      name = "subsonic-player";
      packages = [
        pkgs.flutter
        pkgs.go-task
        pkgs.jdk21
        pkgs.chromium
        android.androidsdk
        config.treefmt.build.wrapper
      ];
    };

    env = [
      {
        name = "ANDROID_HOME";
        value = sdk;
      }
      {
        name = "ANDROID_SDK_ROOT";
        value = sdk;
      }
      {
        # avdmanager writes AVDs under $XDG_CONFIG_HOME/.android when that is
        # set, while the emulator only looks in ~/.android; pin both to one place.
        name = "ANDROID_AVD_HOME";
        eval = "\${XDG_CONFIG_HOME:-$HOME/.config}/.android/avd";
      }
      {
        name = "JAVA_HOME";
        value = pkgs.jdk21.home;
      }
      {
        # The aapt2 Gradle downloads from Maven is a generic-Linux binary and
        # cannot run on NixOS; the SDK's own copy is patched.
        name = "GRADLE_OPTS";
        value = "-Dorg.gradle.project.android.aapt2FromMavenOverride=${sdk}/build-tools/${buildToolsVersion}/aapt2";
      }
      {
        name = "CHROME_EXECUTABLE";
        value = pkgs.lib.getExe pkgs.chromium;
      }
    ];
  };
}
