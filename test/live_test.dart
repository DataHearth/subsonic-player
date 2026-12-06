import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:subsonic_player/subsonic.dart';

/// Talks to a real server. Opt-in, so `task check` and CI stay offline:
/// `SUBSONIC_LIVE_TEST=1 flutter test test/live_test.dart` with the
/// `SUBSONIC_*` variables of `.env` in the environment.
void main() {
  final env = Platform.environment;
  final skip = env['SUBSONIC_LIVE_TEST'] != '1'
      ? 'set SUBSONIC_LIVE_TEST=1 to run'
      : null;

  test('browse a real server', () async {
    final api = Subsonic.login(
      env['SUBSONIC_URL']!,
      env['SUBSONIC_USER']!,
      env['SUBSONIC_PASSWORD']!,
    );
    await api.ping();
    final albums = await api.albums('newest', size: 5);
    expect(albums, isNotEmpty);
    final album = await api.album(albums.first.id);
    expect(album.songs, isNotEmpty);
    expect((await api.artists()), isNotEmpty);
    expect((await api.search(album.songs.first.title)).isEmpty, isFalse);
    await api.playlists();
    await api.starred();
    await api.genres();
    await api.stations();
    await api.randomSongs(size: 3);
    await api.lyrics(album.songs.first.id);
  }, skip: skip);
}
