/// UNWIRED: sample data copied from the design canvas for features no
/// Subsonic server provides. Everything here is fake and shared by several
/// screens, and reachable only behind `app.has(...)`; data that only one
/// screen fakes sits in that screen's file under its own `// UNWIRED:`
/// comment.
library;

import 'package:material_ui/material_ui.dart';

import 'widgets.dart';

/// Tuned radios of "Made for you", shown only behind `app.has('radios')`;
/// opening one plays nothing yet.
class Mix {
  const Mix(this.id, this.name, this.who, this.look);
  final String id, name, who;
  final MixLook look;
}

const mixes = [
  Mix(
    'r-focus',
    'Focus',
    'Jazzhop, low energy',
    MixLook.radio(
      Color(0xFF2F5D50),
      Color(0xFFFFFFFF),
      Icons.center_focus_strong_rounded,
    ),
  ),
  Mix(
    'r-ride',
    'Ride',
    'Fast, loud, no ballads',
    MixLook.radio(
      Color(0xFF7A3B2E),
      Color(0xFFFFFFFF),
      Icons.two_wheeler_rounded,
    ),
  ),
  Mix(
    'r-workout',
    'Workout',
    '170+ BPM, high energy',
    MixLook.radio(Color(0xFF8A5A12), Color(0xFFFFFFFF), Icons.bolt_rounded),
  ),
  Mix(
    'r-wind',
    'Wind down',
    'Calm, warm, slow',
    MixLook.radio(Color(0xFF4B3A78), Color(0xFFFFFFFF), Icons.nightlight_round),
  ),
];

/// Albums outside the library ("New to you"): needs an external catalogue.
class FreshAlbum {
  const FreshAlbum(
    this.title,
    this.artist,
    this.year,
    this.why,
    this.bg,
    this.fg,
  );
  final String title, artist, why;
  final int year;
  final Color bg, fg;
}

const freshAlbums = [
  FreshAlbum(
    'Apex',
    'Unleash the Archers',
    2017,
    'Fast and melodic, like Gamma Ray',
    Color(0xFF14213D),
    Color(0xFFFCA311),
  ),
  FreshAlbum(
    'Resurrection',
    'Galneryus',
    2010,
    'Neo-classical speed metal around 180 BPM',
    Color(0xFF5B1A1A),
    Color(0xFFF2C14E),
  ),
  FreshAlbum(
    'Crystal Empire',
    'Freedom Call',
    2001,
    'Helloween fans play this a lot',
    Color(0xFF1B4965),
    Color(0xFFBEE9E8),
  ),
  FreshAlbum(
    'IV',
    'BADBADNOTGOOD',
    2016,
    'Fits your focus sessions',
    Color(0xFF2D2A32),
    Color(0xFFEDDEA4),
  ),
  FreshAlbum(
    'The Epic',
    'Kamasi Washington',
    2015,
    'Jazz one step beyond jazzhop',
    Color(0xFF3D2B56),
    Color(0xFFE9B44C),
  ),
  FreshAlbum(
    'Heroes of Mighty Magic',
    'Twilight Force',
    2016,
    'Symphonic, like Avantasia',
    Color(0xFF0B3C49),
    Color(0xFFD7F9F1),
  ),
];

/// Listening profiles: Subsonic has one account per login, no profiles.
class Profile {
  const Profile(this.id, this.name, this.sub, this.initial, this.bg, this.ink);
  final String id, name, sub, initial;

  /// Null means the accent colour (the owner's avatar).
  final Color? bg, ink;
}

const profiles = [
  Profile('antoine', 'Antoine', 'You · owner', 'A', null, null),
  Profile(
    'living',
    'Living room',
    'Shared · doesn’t change anyone’s taste',
    'L',
    Color(0xFF3E6B5A),
    Color(0xFFFFFFFF),
  ),
  Profile(
    'guest',
    'Guest',
    'No history kept',
    'G',
    Color(0xFF2A2E37),
    Color(0xFFF4F5F7),
  ),
];
