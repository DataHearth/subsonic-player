import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:subsonic_player/album.dart';
import 'package:subsonic_player/app.dart';
import 'package:subsonic_player/cache.dart';
import 'package:subsonic_player/main.dart';
import 'package:subsonic_player/now_playing.dart';
import 'package:subsonic_player/queue.dart';
import 'package:subsonic_player/subsonic.dart';
import 'package:subsonic_player/theme.dart';
import 'package:subsonic_player/widgets.dart';

Json _ok(Json payload) => {
  'subsonic-response': {'status': 'ok', 'version': '1.16.1', ...payload},
};

Json _failed(String message) => {
  'subsonic-response': {
    'status': 'failed',
    'error': {'code': 0, 'message': message},
  },
};

Json _song(String id, {String artist = 'Helloween', String? reason}) => {
  'id': id,
  'title': 'Song $id',
  'artist': artist,
  'duration': 200,
  if (reason != null) 'undertone': {'reason': reason, 'new': true},
};

Json _songs(List<Json> songs) => _ok({
  'songs': {'song': songs},
});

final _keeper = {
  'id': 'al-1',
  'name': 'Keeper',
  'artist': 'Helloween',
  'artistId': 'ar-1',
  'song': [_song('k1')],
};

Json _albums(List<Json> albums) => _ok({
  'albumList2': {'album': albums},
});

/// Every request a fake server got.
final asked = <Uri>[];

String _method(Uri u) =>
    u.path.replaceFirst('/rest/', '').replaceFirst(RegExp(r'\.view$'), '');

Json _default(Uri url) => switch (_method(url)) {
  'undertone/getContinuation' => _songs([
    _song('d', artist: 'Gamma Ray', reason: 'Similar to Helloween'),
    _song('e', artist: 'Stratovarius', reason: 'Similar to Helloween'),
  ]),
  'getAlbum' => _ok({'album': _keeper}),
  'getArtist' => _ok({
    'artist': {
      'id': 'ar-1',
      'name': 'Helloween',
      'album': [
        _keeper,
        {'id': 'al-2', 'name': 'Walls of Jericho', 'artist': 'Helloween'},
      ],
    },
  }),
  'undertone/getSimilarAlbums' => _albums([
    {'id': 'al-3', 'name': 'Land of the Free', 'artist': 'Gamma Ray'},
    {'id': 'al-4', 'name': 'Visions', 'artist': 'Stratovarius'},
  ]),
  _ => _failed('Not found'),
};

/// A server with the engine of step one; [answers] replace its default
/// answers by method name.
Subsonic _server([Map<String, Json> answers = const {}]) => Subsonic(
  base: 'https://music.example.org',
  user: 'ann',
  password: 'sesame',
  client: MockClient((req) async {
    asked.add(req.url);
    final answer = answers[_method(req.url)] ?? _default(req.url);
    return http.Response(jsonEncode(answer), 200);
  }),
);

Iterable<Uri> _asks(String method) =>
    asked.where((u) => _method(u) == 'undertone/$method');

const _stepOne = {
  'mixes',
  'rediscover',
  'similarAlbums',
  'continuation',
  'preferences',
};

Engine _engine([Set<String> features = _stepOne]) =>
    Engine(features, EnginePrefs.fromJson({'enabled': true}));

void _queue(List<Json> songs, {int index = 0}) => app
  ..queue = [for (final s in songs) Song.fromJson(s)]
  ..index = index;

List<String> _ids() => [for (final s in app.queue) s.id];

Future<void> _pump(WidgetTester tester, Widget screen) async {
  tester.view
    ..physicalSize = const Size(800, 2000)
    ..devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    MaterialApp(
      scaffoldMessengerKey: messengerKey,
      theme: buildTheme(Brightness.dark),
      home: Scaffold(body: screen),
    ),
  );
  await tester.pumpAndSettle();
}

/// The player moving to track [i], then whatever it set off.
Future<void> _moveTo(WidgetTester tester, int i) async {
  app.indexChanged(i);
  await tester.pumpAndSettle();
}

void main() {
  setUpAll(() async {
    SharedPreferences.setMockInitialValues({});
    app.prefs = await SharedPreferences.getInstance();
    final dir = Directory.systemTemp.createTempSync('undertone-test');
    TestWidgetsFlutterBinding.ensureInitialized();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
          const MethodChannel('plugins.flutter.io/path_provider'),
          (_) async => dir.path,
        );
    await initCache();
  });

  setUp(() {
    asked.clear();
    app
      ..api = _server()
      ..engine = _engine()
      ..live = null;
    _queue([_song('a'), _song('b'), _song('c')]);
  });

  group('the queue that keeps going', () {
    testWidgets('the queue grows when its last track starts', (tester) async {
      await _pump(tester, const SizedBox());
      await _moveTo(tester, 1);
      expect(_asks('getContinuation'), isEmpty);

      await _moveTo(tester, 2);
      expect(_ids(), ['a', 'b', 'c', 'd', 'e']);
      final ask = _asks('getContinuation').single;
      expect(ask.queryParametersAll['id'], ['a', 'b', 'c']);
      expect(ask.queryParameters['count'], '20');
      expect(app.player.audioSources, hasLength(2));
    });

    testWidgets('it sends the last 50 tracks of a long queue', (tester) async {
      await _pump(tester, const SizedBox());
      _queue([for (var i = 0; i < 60; i++) _song('s$i')]);
      await _moveTo(tester, 59);
      expect(_asks('getContinuation').single.queryParametersAll['id'], [
        for (var i = 10; i < 60; i++) 's$i',
      ]);
    });

    testWidgets('it asks once per queue end', (tester) async {
      app.api = _server({'undertone/getContinuation': _songs(const [])});
      await _pump(tester, const SizedBox());
      await _moveTo(tester, 2);
      await _moveTo(tester, 1);
      await _moveTo(tester, 2);
      expect(_asks('getContinuation'), hasLength(1));
      expect(_ids(), ['a', 'b', 'c']);
    });

    testWidgets('an index that only passes by the end adds nothing', (
      tester,
    ) async {
      await _pump(tester, const SizedBox());
      app.indexChanged(2);
      await _moveTo(tester, 0);
      expect(_ids(), ['a', 'b', 'c']);

      await _moveTo(tester, 2);
      expect(_ids(), ['a', 'b', 'c', 'd', 'e']);
    });

    testWidgets('nothing happens without the feature', (tester) async {
      app.engine = _engine(_stepOne.difference({'continuation'}));
      await _pump(tester, const SizedBox());
      await _moveTo(tester, 2);
      expect(_asks('getContinuation'), isEmpty);
      expect(_ids(), ['a', 'b', 'c']);
    });

    testWidgets('a live station shows no cover of the queue behind it', (
      tester,
    ) async {
      _queue([
        {..._song('a'), 'coverArt': 'al-1'},
      ]);
      app.live = Station.fromJson({
        'id': 'st-1',
        'name': 'Groove Salad',
        'streamUrl': 'https://radio.example.org/groove',
      });
      for (final screen in [const MiniPlayer(), const NowPlayingScreen()]) {
        await _pump(tester, screen);
        expect(
          tester.widgetList<Cover>(find.byType(Cover)).map((c) => c.artId),
          [null],
        );
      }
      expect(find.text('LIVE'), findsOneWidget);
    });

    testWidgets('the mini player centres its cover and its button', (
      tester,
    ) async {
      _queue([_song('a')]);
      await _pump(
        tester,
        const Align(alignment: Alignment.bottomCenter, child: MiniPlayer()),
      );
      final bar = tester.getCenter(find.byType(AnimatedContainer)).dy;
      expect(tester.getCenter(find.byType(Cover)).dy, bar);
      expect(tester.getCenter(find.byType(IconTap)).dy, bar);
    });

    testWidgets('nothing happens while a station is live', (tester) async {
      app.live = Station.fromJson({'id': 'st-1', 'name': 'FIP'});
      await _pump(tester, const SizedBox());
      await _moveTo(tester, 2);
      expect(_asks('getContinuation'), isEmpty);
      expect(_ids(), ['a', 'b', 'c']);
    });

    testWidgets('a failing call leaves the queue and shows no toast', (
      tester,
    ) async {
      app.api = _server({'undertone/getContinuation': _failed('engine broke')});
      await _pump(tester, const SizedBox());
      await _moveTo(tester, 2);
      expect(_asks('getContinuation'), hasLength(1));
      expect(_ids(), ['a', 'b', 'c']);
      expect(find.byType(SnackBar), findsNothing);
    });

    testWidgets('a malformed answer leaves the queue and shows no toast', (
      tester,
    ) async {
      app.api = _server({
        'undertone/getContinuation': _ok({
          'songs': {'song': 'oops'},
        }),
      });
      await _pump(tester, const SizedBox());
      await _moveTo(tester, 2);
      expect(_asks('getContinuation'), hasLength(1));
      expect(_ids(), ['a', 'b', 'c']);
      expect(find.byType(SnackBar), findsNothing);
    });
  });

  group('why a track plays', () {
    testWidgets('a queue row shows the reason after the artist, and NEW', (
      tester,
    ) async {
      _queue([
        _song('a', artist: 'Blind Guardian'),
        _song('b', artist: 'Gamma Ray', reason: 'Similar to Helloween'),
        _song('c', artist: 'Kamelot'),
      ]);
      await _pump(tester, const QueueScreen());
      expect(find.text('Gamma Ray · Similar to Helloween'), findsOneWidget);
      expect(find.text('NEW'), findsOneWidget);
      expect(find.text('Kamelot'), findsOneWidget);
    });

    testWidgets('without the feature a queue row shows the artist alone', (
      tester,
    ) async {
      app.engine = null;
      _queue([
        _song('a', artist: 'Blind Guardian'),
        _song('b', artist: 'Gamma Ray', reason: 'Similar to Helloween'),
      ]);
      await _pump(tester, const QueueScreen());
      expect(find.text('Gamma Ray'), findsOneWidget);
      expect(find.textContaining('Similar to'), findsNothing);
      expect(find.text('NEW'), findsNothing);
    });

    testWidgets('the end of the queue says it keeps going', (tester) async {
      app.api = _server({'undertone/getContinuation': _songs(const [])});
      app.index = 2;
      await _pump(tester, const QueueScreen());
      expect(
        find.text(
          'Nothing else queued. Radio will keep going with similar music.',
        ),
        findsOneWidget,
      );

      app.engine = null;
      await _pump(tester, const QueueScreen());
      expect(find.text('Nothing else queued.'), findsOneWidget);
    });

    testWidgets('up next shows the reason and NEW', (tester) async {
      _queue([
        _song('a', artist: 'Blind Guardian', reason: 'You play it a lot'),
        _song('b', artist: 'Gamma Ray', reason: 'Similar to Helloween'),
      ]);
      await _pump(tester, const NowPlayingScreen());
      expect(find.text('UP NEXT'), findsOneWidget);
      expect(find.text('Similar to Helloween'), findsOneWidget);
      expect(find.text('NEW'), findsOneWidget);
    });

    testWidgets('the why sheet shows the reason and no Key or Energy', (
      tester,
    ) async {
      _queue([
        _song('a', artist: 'Gamma Ray', reason: 'Similar to Helloween'),
        _song('b'),
      ]);
      await _pump(tester, const NowPlayingScreen());
      await tester.tap(find.text('Why this?'));
      await tester.pumpAndSettle();
      expect(find.text('Why you’re hearing this'), findsOneWidget);
      expect(find.text('Similar to Helloween'), findsOneWidget);
      expect(find.text('KEY'), findsNothing);
      expect(find.text('ENERGY'), findsNothing);
    });

    testWidgets('the why sheet offers no feedback the engine cannot take', (
      tester,
    ) async {
      _queue([
        _song('a', artist: 'Gamma Ray', reason: 'Similar to Helloween'),
        _song('b'),
      ]);
      await _pump(tester, const NowPlayingScreen());
      await tester.tap(find.text('Why this?'));
      await tester.pumpAndSettle();
      expect(find.text('More like this'), findsNothing);
      expect(find.text('Less like this'), findsNothing);
      expect(find.text('Don’t use this artist in my mixes'), findsNothing);
    });

    testWidgets('no why entry for a song without a reason', (tester) async {
      await _pump(tester, const NowPlayingScreen());
      expect(find.text('Why this?'), findsNothing);
    });
  });

  testWidgets('playing an artist plays its albums', (tester) async {
    await _pump(tester, const ArtistScreen('ar-1'));
    await tester.tap(find.text('Play'));
    await tester.pumpAndSettle();
    expect(
      asked
          .where((u) => _method(u) == 'getAlbum')
          .map((u) => u.queryParameters['id']),
      unorderedEquals(['al-1', 'al-2']),
    );
    expect(_ids(), ['k1', 'k1']);
    expect(app.from, 'Helloween');
  });

  group('an artist whose albums answer one at a time', () {
    /// Answers `getAlbum` for [held] only once the completer it returns
    /// completes.
    Completer<void> hold(String held) {
      final release = Completer<void>();
      app.api = Subsonic(
        base: 'https://music.example.org',
        user: 'ann',
        password: 'sesame',
        client: MockClient((req) async {
          final id = req.url.queryParameters['id'];
          if (_method(req.url) != 'getAlbum') {
            return http.Response(jsonEncode(_default(req.url)), 200);
          }
          if (id == held) await release.future;
          return http.Response(
            jsonEncode(
              _ok({
                'album': {
                  'id': id,
                  'song': [_song('$id-1'), _song('$id-2')],
                },
              }),
            ),
            200,
          );
        }),
      );
      return release;
    }

    testWidgets('the first album plays before the others are known', (
      tester,
    ) async {
      final second = hold('al-2');
      await _pump(tester, const ArtistScreen('ar-1'));
      await tester.tap(find.text('Play'));
      await tester.pumpAndSettle();
      expect(_ids(), ['al-1-1', 'al-1-2']);

      second.complete();
      await tester.pumpAndSettle();
      expect(_ids(), ['al-1-1', 'al-1-2', 'al-2-1', 'al-2-2']);
    });

    testWidgets('an album that answers first still waits its turn', (
      tester,
    ) async {
      final first = hold('al-1');
      await _pump(tester, const ArtistScreen('ar-1'));
      await tester.tap(find.text('Play'));
      await tester.pumpAndSettle();
      expect(_ids(), ['a', 'b', 'c']);

      first.complete();
      await tester.pumpAndSettle();
      expect(_ids(), ['al-1-1', 'al-1-2', 'al-2-1', 'al-2-2']);
    });

    testWidgets('shuffled, it waits for every album and starts on any song', (
      tester,
    ) async {
      final started = <String>{};
      for (var i = 0; i < 40 && started.length < 4; i++) {
        _queue([_song('a')]);
        final second = hold('al-2');
        await _pump(tester, const ArtistScreen('ar-1'));
        await tester.tap(find.text('Shuffle'));
        await tester.pumpAndSettle();
        expect(_ids(), ['a']);

        second.complete();
        await tester.pumpAndSettle();
        expect(_ids(), ['al-1-1', 'al-1-2', 'al-2-1', 'al-2-2']);
        expect(app.shuffle, isTrue);
        started.add(app.current!.id);
        await tester.pumpWidget(const SizedBox());
      }
      expect(started, hasLength(4));
      unawaited(app.player.setShuffleModeEnabled(false));
    });

    testWidgets('shuffled, another queue started meanwhile is left alone', (
      tester,
    ) async {
      final second = hold('al-2');
      await _pump(tester, const ArtistScreen('ar-1'));
      await tester.tap(find.text('Shuffle'));
      await tester.pumpAndSettle();
      unawaited(app.play([Song.fromJson(_song('x'))]));

      second.complete();
      await tester.pumpAndSettle();
      expect(_ids().first, 'x');
      expect(_ids(), isNot(contains('al-2-1')));
    });

    testWidgets('another queue started meanwhile is left alone', (
      tester,
    ) async {
      final second = hold('al-2');
      await _pump(tester, const ArtistScreen('ar-1'));
      await tester.tap(find.text('Play'));
      await tester.pumpAndSettle();
      unawaited(app.play([Song.fromJson(_song('x'))]));

      second.complete();
      await tester.pumpAndSettle();
      expect(_ids().first, 'x');
      expect(_ids(), isNot(contains('al-2-1')));
    });
  });

  group('fans also play', () {
    testWidgets('the album shows the server\'s similar albums', (tester) async {
      await _pump(tester, const AlbumScreen('al-1'));
      expect(find.text('Fans also play'), findsOneWidget);
      expect(find.text('Land of the Free'), findsOneWidget);
      expect(find.text('Gamma Ray'), findsOneWidget);
      expect(find.text('Visions'), findsOneWidget);
      expect(find.text('More by Helloween'), findsNothing);
      expect(_asks('getSimilarAlbums').single.queryParameters['id'], 'al-1');
    });

    testWidgets('no similar albums: more by the artist', (tester) async {
      app.api = _server({'undertone/getSimilarAlbums': _albums(const [])});
      await _pump(tester, const AlbumScreen('al-1'));
      expect(find.text('Fans also play'), findsNothing);
      expect(find.text('More by Helloween'), findsOneWidget);
      expect(find.text('Walls of Jericho'), findsOneWidget);
    });

    testWidgets('a failing call: more by the artist, no toast', (tester) async {
      app.api = _server({'undertone/getSimilarAlbums': _failed('broke')});
      await _pump(tester, const AlbumScreen('al-1'));
      expect(find.text('Fans also play'), findsNothing);
      expect(find.text('More by Helloween'), findsOneWidget);
      expect(find.byType(SnackBar), findsNothing);
    });

    testWidgets('without the feature: more by the artist', (tester) async {
      app.engine = null;
      await _pump(tester, const AlbumScreen('al-1'));
      expect(find.text('Fans also play'), findsNothing);
      expect(find.text('More by Helloween'), findsOneWidget);
      expect(_asks('getSimilarAlbums'), isEmpty);
    });
  });
}
