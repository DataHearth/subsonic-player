import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:subsonic_player/app.dart';
import 'package:subsonic_player/home.dart';
import 'package:subsonic_player/library.dart';
import 'package:subsonic_player/main.dart';
import 'package:subsonic_player/playlist.dart';
import 'package:subsonic_player/settings.dart';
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

Json _albums(List<Json> albums) => _ok({
  'albumList2': {'album': albums},
});

final _keeper = {'id': 'al-1', 'name': 'Keeper', 'artist': 'Helloween'};
final _walls = {
  'id': 'al-2',
  'name': 'Walls of Jericho',
  'artist': 'Helloween',
};

final _twoMixes = _ok({
  'mixes': {
    'mix': [
      {
        'id': 'daily-1',
        'name': 'Power Metal',
        'subtitle': 'Helloween, Gamma Ray, Stratovarius',
        'songCount': 2,
      },
      {
        'id': 'daily-2',
        'name': 'Jazzhop',
        'subtitle': 'Nujabes, BADBADNOTGOOD',
        'songCount': 1,
      },
    ],
  },
});

final _onRepeat = {
  'id': 'on-repeat',
  'kind': 'listening',
  'name': 'On repeat',
  'subtitle': 'Your last 30 days',
  'songCount': 2,
};

/// The listening mixes around a daily one, so that the order shown is the
/// app's and not the answer's.
final _listeningMixes = _ok({
  'mixes': {
    'mix': [
      _onRepeat,
      {
        'id': 'daily-1',
        'kind': 'daily',
        'name': 'Power Metal',
        'subtitle': 'Helloween, Gamma Ray, Stratovarius',
        'songCount': 2,
      },
      {
        'id': 'forgotten',
        'kind': 'listening',
        'name': 'Forgotten favourites',
        'subtitle': 'Loved, not played since spring',
        'songCount': 2,
      },
    ],
  },
});

final _mix = _ok({
  'mix': {
    'id': 'daily-1',
    'name': 'Power Metal',
    'subtitle': 'Helloween, Gamma Ray, Stratovarius',
    'song': [
      {
        'id': 's1',
        'title': 'Eagle Fly Free',
        'artist': 'Helloween',
        'duration': 310,
        'undertone': {'reason': 'Similar to Gamma Ray', 'new': false},
      },
      {
        'id': 's2',
        'title': 'Rebellion in Dreamland',
        'artist': 'Gamma Ray',
        'duration': 530,
      },
    ],
  },
});

/// Every request a fake server got.
final asked = <Uri>[];

String _method(Uri u) =>
    u.path.replaceFirst('/rest/', '').replaceFirst(RegExp(r'\.view$'), '');

Json _default(Uri url) => switch (_method(url)) {
  'getAlbumList2' => _albums([_keeper]),
  'getPlaylists' => _ok({
    'playlists': {'playlist': <Json>[]},
  }),
  'getArtists' => _ok({
    'artists': {'index': <Json>[]},
  }),
  'getInternetRadioStations' => _ok({
    'internetRadioStations': {'internetRadioStation': <Json>[]},
  }),
  'undertone/getMixes' => _twoMixes,
  'undertone/getMix' => _mix,
  'undertone/getRediscover' => _albums([_walls]),
  'undertone/setPreferences' => _ok({
    'preferences': {
      'enabled': true,
      'discovery': int.parse(url.queryParameters['discovery']!),
    },
  }),
  _ => _failed('Not found'),
};

/// A server with the engine of step one; [answers] replace the engine's
/// default answers by method name.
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

/// An engine whose mix is made for its discovery level, reached by runs of
/// the app that keep their answers in [dir], wired as the app wires them.
class _KeptEngine {
  _KeptEngine(this.dir);
  final Directory dir;
  var online = true;
  var discovery = 2;

  Subsonic run() =>
      Subsonic(
          base: 'https://music.example.org',
          user: 'ann',
          password: 'sesame',
          client: MockClient((req) async {
            if (!online) throw http.ClientException('offline');
            asked.add(req.url);
            final method = _method(req.url);
            if (method == 'undertone/setPreferences') {
              discovery = int.parse(req.url.queryParameters['discovery']!);
            }
            final level = 'Level $discovery';
            final answer = switch (method) {
              'getOpenSubsonicExtensions' => _ok({
                'openSubsonicExtensions': [
                  {
                    'name': 'undertone',
                    'versions': [1],
                  },
                ],
              }),
              'undertone/getFeatures' => _ok({'features': _stepOne.toList()}),
              'undertone/getPreferences' => _ok({
                'preferences': {'enabled': true, 'discovery': discovery},
              }),
              'undertone/getMixes' => _ok({
                'mixes': {
                  'mix': [
                    {
                      'id': 'daily-1',
                      'name': level,
                      'subtitle': 'Made at $level',
                      'songCount': 1,
                    },
                  ],
                },
              }),
              'undertone/getMix' => _ok({
                'mix': {
                  'id': 'daily-1',
                  'name': level,
                  'subtitle': 'Made at $level',
                  'song': [
                    {'id': 's$discovery', 'title': 'Song of $level'},
                  ],
                },
              }),
              _ => _default(req.url),
            };
            return http.Response(jsonEncode(answer), 200);
          }),
        )
        ..keep = dir
        ..onFresh = () => app.fresh.value++;
}

Iterable<String> _methods() => asked.map(_method);

const _stepOne = {
  'mixes',
  'rediscover',
  'similarAlbums',
  'continuation',
  'preferences',
};

Engine _engine({int discovery = 2}) => Engine(
  _stepOne,
  EnginePrefs.fromJson({'enabled': true, 'discovery': discovery}),
);

Future<void> _pump(WidgetTester tester, Widget screen) async {
  tester.view
    ..physicalSize = const Size(800, 3000)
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

Finder _tap(String label) =>
    find.byWidgetPredicate((w) => w is Tap && w.label == label);

void main() {
  setUpAll(() async {
    SharedPreferences.setMockInitialValues({});
    app.prefs = await SharedPreferences.getInstance();
    final support = Directory.systemTemp.createTempSync('undertone-test');
    TestWidgetsFlutterBinding.ensureInitialized();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
          const MethodChannel('plugins.flutter.io/path_provider'),
          (_) async => support.path,
        );
    await app.initOffline();
  });

  setUp(() {
    asked.clear();
    app
      ..api = _server()
      ..engine = _engine();
  });

  testWidgets('made for you lists the server\'s mixes', (tester) async {
    await _pump(tester, const HomeScreen());
    expect(find.text('Made for you'), findsOneWidget);
    expect(find.text('Power Metal'), findsOneWidget);
    expect(find.text('Helloween, Gamma Ray, Stratovarius'), findsOneWidget);
    expect(find.text('Jazzhop'), findsOneWidget);
    expect(find.text('Nujabes, BADBADNOTGOOD'), findsOneWidget);
    expect(find.text('DAILY MIX'), findsNWidgets(2));
    expect(find.text('01'), findsOneWidget);
    expect(find.text('02'), findsOneWidget);
  });

  testWidgets('a listening mix says so, without a number, after the daily '
      'mixes and before the radios', (tester) async {
    app
      ..api = _server({'undertone/getMixes': _listeningMixes})
      ..engine = Engine({
        ..._stepOne,
        'radios',
      }, EnginePrefs.fromJson({'enabled': true}));
    await _pump(tester, const HomeScreen());
    expect(find.text('YOUR LISTENING'), findsNWidgets(2));
    expect(find.text('DAILY MIX'), findsOneWidget);
    expect(find.text('01'), findsOneWidget);
    expect(
      tester
          .widgetList<MixBackdrop>(find.byType(MixBackdrop))
          .map((b) => b.look.pattern)
          .take(3),
      [null, MixPattern.repeat, MixPattern.forgotten],
    );
    double x(String name) => tester.getTopLeft(find.text(name)).dx;
    expect(x('Power Metal'), lessThan(x('On repeat')));
    expect(x('On repeat'), lessThan(x('Forgotten favourites')));
    expect(x('Forgotten favourites'), lessThan(x('Focus')));
  });

  testWidgets('the header of a listening mix says so, without a number', (
    tester,
  ) async {
    await _pump(
      tester,
      PlaylistScreen.serverMix(ServerMix.fromJson(_onRepeat)),
    );
    expect(find.text('YOUR LISTENING'), findsOneWidget);
    expect(find.text('01'), findsNothing);
    expect(
      tester.widget<MixBackdrop>(find.byType(MixBackdrop)).look.pattern,
      MixPattern.repeat,
    );
  });

  test('a listening mix of another id keeps one of the two looks', () {
    MixLook look(String id) =>
        MixLook.of(ServerMix.fromJson({'id': id, 'kind': 'listening'}));
    expect(look('late-night').pattern, isNotNull);
    expect(look('late-night').n, isNull);
    expect(look('late-night').pattern, look('late-night').pattern);
    expect(look('late-night').pattern, isNot(look('late-nighu').pattern));
  });

  testWidgets('no mixes hides the section', (tester) async {
    app.api = _server({
      'undertone/getMixes': _ok({
        'mixes': {'mix': <Json>[]},
      }),
    });
    await _pump(tester, const HomeScreen());
    expect(find.text('Made for you'), findsNothing);
    expect(find.text('Rediscover'), findsOneWidget);
  });

  testWidgets('a failing mixes call hides the section and shows no toast', (
    tester,
  ) async {
    app.api = _server({'undertone/getMixes': _failed('mixes broke')});
    await _pump(tester, const HomeScreen());
    expect(find.text('Made for you'), findsNothing);
    expect(find.text('mixes broke'), findsNothing);
    expect(find.byType(SnackBar), findsNothing);
  });

  testWidgets('a failing recent albums call keeps Liked songs', (tester) async {
    app.api = _server({'getAlbumList2': _failed('Server error')});
    await _pump(tester, const HomeScreen());
    expect(find.text('Liked songs'), findsOneWidget);
    expect(find.text('Server error'), findsOneWidget);
  });

  testWidgets('a theme change repaints the page behind a tab', (tester) async {
    Widget shell(ThemeMode mode) => MaterialApp(
      scaffoldMessengerKey: messengerKey,
      theme: buildTheme(Brightness.light),
      darkTheme: buildTheme(Brightness.dark),
      themeMode: mode,
      home: const Shell(),
    );
    await tester.pumpWidget(shell(ThemeMode.light));
    await tester.pumpAndSettle();
    await tester.pumpWidget(shell(ThemeMode.dark));
    await tester.pumpAndSettle();
    final page = tester.widget<ColoredBox>(
      find
          .ancestor(
            of: find.byType(HomeScreen),
            matching: find.byType(ColoredBox),
          )
          .first,
    );
    expect(page.color, UT.darkTokens.bg);
  });

  testWidgets('opening a mix plays the server\'s songs', (tester) async {
    await _pump(tester, const HomeScreen());
    await tester.tap(find.text('Power Metal'));
    await tester.pumpAndSettle();
    expect(
      asked
          .where((u) => u.path.endsWith('/undertone/getMix.view'))
          .single
          .queryParameters['id'],
      'daily-1',
    );
    final first = tester.getTopLeft(find.text('Eagle Fly Free'));
    final second = tester.getTopLeft(find.text('Rebellion in Dreamland'));
    expect(first.dy, lessThan(second.dy));
    expect(find.text('Made for you · 2 songs · 14 min'), findsOneWidget);
    expect(find.text('Helloween, Gamma Ray, Stratovarius'), findsOneWidget);
  });

  testWidgets('rediscover lists the server\'s albums', (tester) async {
    await _pump(tester, const HomeScreen());
    expect(find.text('Rediscover'), findsOneWidget);
    expect(find.text('Walls of Jericho'), findsOneWidget);
  });

  testWidgets('rediscover says when the album was last played here', (
    tester,
  ) async {
    app.recordPlay(
      Song.fromJson({'id': 'w1', 'title': 'Walls', 'albumId': 'al-2'}),
    );
    await _pump(tester, const HomeScreen());
    expect(find.text('Helloween · Last played today'), findsOneWidget);
  });

  testWidgets('a settings switch flips what the engine answered last', (
    tester,
  ) async {
    app.api = _server({
      'undertone/setPreferences': _ok({
        'preferences': {'enabled': true, 'learnPlays': false},
      }),
    });
    await _pump(tester, const SettingsScreen());
    final row = find.text('Learn from what I play');
    for (var i = 0; i < 2; i++) {
      await tester.ensureVisible(row);
      await tester.tap(row);
      await tester.pumpAndSettle();
    }
    expect(
      [
        for (final u in asked)
          if (u.path.endsWith('/undertone/setPreferences.view'))
            u.queryParameters['learnPlays'],
      ],
      ['false', 'true'],
    );
  });

  testWidgets('rediscover is hidden when empty', (tester) async {
    app.api = _server({'undertone/getRediscover': _albums(const [])});
    await _pump(tester, const HomeScreen());
    expect(find.text('Rediscover'), findsNothing);
  });

  testWidgets('the discovery control shows and changes the engine\'s level', (
    tester,
  ) async {
    app.engine = _engine(discovery: 3);
    await _pump(tester, const HomeScreen());
    expect(find.text('Adventurous'), findsOneWidget);
    expect(find.text('50 % new to you'), findsOneWidget);
    final mixesBefore = _methods().where((m) => m == 'undertone/getMixes');
    expect(mixesBefore, hasLength(1));

    await tester.tap(_tap('Uncharted'));
    await tester.pumpAndSettle();
    final set = asked.singleWhere(
      (u) => u.path.endsWith('/undertone/setPreferences.view'),
    );
    expect(set.queryParameters['discovery'], '4');
    for (final key in [
      'enabled',
      'learnPlays',
      'learnSkips',
      'learnFavourites',
    ]) {
      expect(set.queryParameters.containsKey(key), isFalse, reason: key);
    }
    expect(app.engine!.prefs.discovery, 4);
    expect(find.text('75 % new to you'), findsOneWidget);
    expect(_methods().where((m) => m == 'undertone/getMixes'), hasLength(2));
    expect(app.prefs.getString('s.discovery'), isNull);
  });

  testWidgets('the library lists the server\'s mixes', (tester) async {
    await _pump(tester, const LibraryScreen());
    expect(find.text('Power Metal'), findsOneWidget);
    expect(
      find.text('Daily mix · Helloween, Gamma Ray, Stratovarius'),
      findsOneWidget,
    );
  });

  testWidgets('the library says which mixes are listening ones', (
    tester,
  ) async {
    app.api = _server({'undertone/getMixes': _listeningMixes});
    await _pump(tester, const LibraryScreen());
    expect(find.text('Your listening · Your last 30 days'), findsOneWidget);
    expect(
      find.text('Daily mix · Helloween, Gamma Ray, Stratovarius'),
      findsOneWidget,
    );
    expect(find.text('01'), findsOneWidget);
  });

  testWidgets('the library without the feature lists no mixes', (tester) async {
    app.engine = null;
    await _pump(tester, const LibraryScreen());
    expect(find.text('Keeper'), findsOneWidget);
    expect(find.text('Power Metal'), findsNothing);
    expect(_methods(), isNot(contains('undertone/getMixes')));
  });

  group('with kept answers', () {
    late Directory dir;
    setUp(() => dir = Directory.systemTemp.createTempSync('undertone-test'));
    tearDown(() => dir.deleteSync(recursive: true));

    /// One run of the app on [engine]: a new client, as at start.
    Future<void> start(
      WidgetTester tester,
      _KeptEngine engine,
      Widget screen,
    ) async {
      await tester.pumpWidget(const SizedBox());
      app
        ..api = engine.run()
        ..engine = _engine(discovery: engine.discovery);
      await _pump(tester, screen);
    }

    testWidgets('a new level shows its mixes right after the start', (
      tester,
    ) async {
      final engine = _KeptEngine(dir);
      await start(tester, engine, const HomeScreen());
      expect(find.text('Level 2'), findsOneWidget);

      // The next run opens on the kept mixes, and the user changes the level
      // while the check behind them is still the latest answer.
      await start(tester, engine, const HomeScreen());
      expect(find.text('Level 2'), findsOneWidget);
      await tester.tap(_tap('Uncharted'));
      await tester.pumpAndSettle();
      expect(find.text('Level 4'), findsOneWidget);
      expect(find.text('Level 2'), findsNothing);
      await tester.pump(const Duration(seconds: 6));
    });

    testWidgets('offline with kept answers, engine sections end and hide', (
      tester,
    ) async {
      final engine = _KeptEngine(dir);
      await start(tester, engine, const HomeScreen());
      await tester.tap(find.text('Level 2'));
      await tester.pumpAndSettle();
      expect(find.text('Song of Level 2'), findsOneWidget);

      // The kept answers come first; the checks behind them cannot reach
      // the server, and the screens ask again. _pump settles, so a spinner
      // that never ends fails it, as does an error no builder hears.
      engine.online = false;
      await start(tester, engine, const HomeScreen());
      expect(find.byType(CircularProgressIndicator), findsNothing);
      expect(find.byType(SnackBar), findsNothing);
      expect(find.text('Discovery'), findsOneWidget);
      expect(find.text('Made for you'), findsNothing);
      expect(find.text('Rediscover'), findsNothing);

      await start(
        tester,
        engine,
        PlaylistScreen.serverMix(ServerMix.fromJson({'id': 'daily-1'})),
      );
      expect(find.byType(CircularProgressIndicator), findsNothing);
      expect(find.byType(SnackBar), findsNothing);
      expect(find.textContaining('Can’t reach the server'), findsOneWidget);
      await tester.pump(const Duration(seconds: 6));
    });
  });
}
