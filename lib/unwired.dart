/// UNWIRED: sample data copied from the design canvas for features no
/// Subsonic server provides. Everything here is fake and shared by several
/// screens; data that only one screen fakes sits in that screen's file under
/// its own `// UNWIRED:` comment.
library;

import 'package:material_ui/material_ui.dart';

/// "Made for you" tiles. Daily mixes and tuned radios need a recommendation
/// engine; opening one plays random songs from the server instead.
class Mix {
  const Mix(
    this.id,
    this.name,
    this.who,
    this.bg,
    this.ink, {
    this.n,
    this.icon,
  });
  final String id, name, who;
  final Color bg, ink;

  /// Daily mixes carry a number, radios an icon.
  final String? n;
  final IconData? icon;
  bool get radio => n == null;
  String get eyebrow => radio ? 'Radio' : 'Daily mix';
}

const mixes = [
  Mix(
    'm1',
    'Speed & Steel',
    'Helloween, Gamma Ray, Stratovarius',
    Color(0xFFD9573B),
    Color(0xFF1A0F0A),
    n: '01',
  ),
  Mix(
    'm2',
    'Late Shift',
    'Nujabes, BADBADNOTGOOD and jazzhop',
    Color(0xFF3E6B5A),
    Color(0xFFFFFFFF),
    n: '02',
  ),
  Mix(
    'm3',
    'Frenchcore Rush',
    'Dr. Peacock, Sefa and more',
    Color(0xFF5B3FA0),
    Color(0xFFFFFFFF),
    n: '03',
  ),
  Mix(
    'm4',
    'Classic Riffs',
    'Aerosmith, Iron Maiden and more',
    Color(0xFFA4672B),
    Color(0xFFFFFFFF),
    n: '04',
  ),
  Mix(
    'r-focus',
    'Focus',
    'Jazzhop, low energy',
    Color(0xFF2F5D50),
    Color(0xFFFFFFFF),
    icon: Icons.center_focus_strong_rounded,
  ),
  Mix(
    'r-ride',
    'Ride',
    'Fast, loud, no ballads',
    Color(0xFF7A3B2E),
    Color(0xFFFFFFFF),
    icon: Icons.two_wheeler_rounded,
  ),
  Mix(
    'r-workout',
    'Workout',
    '170+ BPM, high energy',
    Color(0xFF8A5A12),
    Color(0xFFFFFFFF),
    icon: Icons.bolt_rounded,
  ),
  Mix(
    'r-wind',
    'Wind down',
    'Calm, warm, slow',
    Color(0xFF4B3A78),
    Color(0xFFFFFFFF),
    icon: Icons.nightlight_round,
  ),
];

/// Discovery level (0–4): stored in settings as `discovery`, read by nothing.
const discoveryLabels = [
  'Mostly favourites',
  'Comfort zone',
  'Balanced',
  'Adventurous',
  'Uncharted',
];
const discoveryPcts = ['5 %', '15 %', '30 %', '50 %', '75 %'];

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
