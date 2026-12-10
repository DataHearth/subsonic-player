import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:subsonic_player/app.dart';
import 'package:subsonic_player/cache.dart';
import 'package:subsonic_player/offline.dart';
import 'package:subsonic_player/settings.dart';
import 'package:subsonic_player/subsonic.dart';
import 'package:subsonic_player/theme.dart';

Json _ok([Json payload = const {}]) => {
  'subsonic-response': {'status': 'ok', 'version': '1.16.1', ...payload},
};

Json _failed(String message, [int code = 0]) => {
  'subsonic-response': {
    'status': 'failed',
    'error': {'code': code, 'message': message},
  },
};

Json _song(String id) => {
  'id': id,
  'title': 'Song $id',
  'artist': 'Helloween',
  'duration': 200,
};

/// Every request a fake server got.
final asked = <Uri>[];

String _method(Uri u) =>
    u.path.replaceFirst('/rest/', '').replaceFirst(RegExp(r'\.view$'), '');

bool _always() => true;

/// A server with an engine; [failing] lists the methods that answer an
/// error [code], `*` standing for all of them.
Subsonic _server({
  String user = 'ann',
  Set<String> failing = const {},
  int code = 0,
  Json preferences = const {},
  List<String> features = const ['preferences'],
  bool Function() reachable = _always,
}) => Subsonic(
  base: 'https://music.example.org',
  user: user,
  password: 'sesame',
  client: MockClient((req) async {
    asked.add(req.url);
    if (!reachable()) throw http.ClientException('offline');
    final method = _method(req.url);
    final answer = failing.contains(method) || failing.contains('*')
        ? _failed('engine broke', code)
        : switch (method) {
            'getOpenSubsonicExtensions' => _ok({
              'openSubsonicExtensions': [
                {
                  'name': 'undertone',
                  'versions': [1],
                },
              ],
            }),
            'undertone/getFeatures' => _ok({'features': features}),
            'undertone/getPreferences' ||
            'undertone/setPreferences' => _ok({'preferences': preferences}),
            _ => _ok(),
          };
    return http.Response(jsonEncode(answer), 200);
  }),
);

Iterable<Uri> _scrobbles() => asked.where(
  (u) => _method(u) == 'scrobble' && u.queryParameters['submission'] == 'true',
);

Iterable<Uri> _reports() =>
    asked.where((u) => _method(u) == 'undertone/reportPlay');

Engine _engine({
  bool enabled = true,
  bool learnPlays = true,
  Set<String> features = const {'preferences'},
}) => Engine(
  features,
  EnginePrefs.fromJson({'enabled': enabled, 'learnPlays': learnPlays}),
);

late Directory support;

File get _pending => File('${support.path}/pending-plays.jsonl');

File get _playing => File('${support.path}/playing.json');

List<String> _lines() =>
    _pending.existsSync() ? _pending.readAsLinesSync() : const [];

Future<void> _pump(WidgetTester tester, Widget screen) async {
  tester.view
    ..physicalSize = const Size(800, 4000)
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
    support = Directory.systemTemp.createTempSync('undertone-test');
    TestWidgetsFlutterBinding.ensureInitialized();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
          const MethodChannel('plugins.flutter.io/path_provider'),
          (_) async => support.path,
        );
    await initCache();
    await app.initOffline();
  });

  /// Starts every test on track a of a, b, c, heard since now, with an
  /// engine that learns from plays.
  setUp(() {
    app
      ..engine = null
      ..live = null
      ..queue = [
        for (final id in ['a', 'b', 'c']) Song.fromJson(_song(id)),
      ]
      ..index = -1
      ..indexChanged(0)
      ..api = _server()
      ..engine = _engine();
    for (final f in [_pending, _playing]) {
      if (f.existsSync()) f.deleteSync();
    }
    asked.clear();
  });

  group('reporting plays', () {
    testWidgets(
      'a finished track is reported with its start time and seconds',
      (tester) async {
        final before = DateTime.now().millisecondsSinceEpoch;
        app
          ..index = -1
          ..indexChanged(0);
        final after = DateTime.now().millisecondsSinceEpoch;
        await _pump(tester, const SizedBox());
        app.positionChanged(const Duration(seconds: 200));
        await _moveTo(tester, 1);
        final q = _reports().single.queryParameters;
        expect(q['id'], 'a');
        expect(int.parse(q['time']!), inInclusiveRange(before, after));
        expect(q['played'], '200');
        expect(q.containsKey('context'), isFalse);
        expect(_lines(), isEmpty);
      },
    );

    testWidgets('a song of a radio is reported as one', (tester) async {
      app
        ..queue = [
          Song.fromJson(_song('r'), context: 'radio'),
          Song.fromJson(_song('b')),
        ]
        ..index = -1
        ..indexChanged(0);
      await _pump(tester, const SizedBox());
      app.positionChanged(const Duration(seconds: 12));
      await _moveTo(tester, 1);
      expect(_reports().single.queryParameters['context'], 'radio');
    });

    testWidgets('the songs of a mix are reported as such, the songs of a '
        'playlist are not', (tester) async {
      final songs = [Song.fromJson(_song('m')), Song.fromJson(_song('n'))];
      await _pump(tester, const SizedBox());
      for (final (key, context) in [
        ('mix:daily-1', 'mix'),
        ('playlist:7', null),
      ]) {
        asked.clear();
        app
          ..queue = Pack.list(key, 'Power Metal', songs).songs
          ..index = -1
          ..indexChanged(0);
        app.positionChanged(const Duration(seconds: 12));
        await _moveTo(tester, 1);
        expect(_reports().single.queryParameters['context'], context);
      }
    });

    testWidgets('a track left after 12 seconds is reported with 12', (
      tester,
    ) async {
      await _pump(tester, const SizedBox());
      app.positionChanged(const Duration(seconds: 12));
      await _moveTo(tester, 1);
      expect(_reports().single.queryParameters['played'], '12');
    });

    testWidgets('one left before 1 second is not reported', (tester) async {
      await _pump(tester, const SizedBox());
      app.positionChanged(const Duration(milliseconds: 900));
      await _moveTo(tester, 1);
      expect(_reports(), isEmpty);
      expect(_lines(), isEmpty);
    });

    testWidgets('a track left for a station is reported', (tester) async {
      await _pump(tester, const SizedBox());
      app.positionChanged(const Duration(seconds: 30));
      // The player never finishes loading a station in a test.
      unawaited(
        app.playStation(
          Station.fromJson({'id': 'st-1', 'name': 'FIP', 'streamUrl': ''}),
        ),
      );
      await tester.pumpAndSettle();
      expect(_reports().single.queryParameters['id'], 'a');
    });

    for (final (what, engine) in [
      ('without an engine', null),
      ('with recommendations off', _engine(enabled: false)),
      ('with learn-from-plays off', _engine(learnPlays: false)),
    ]) {
      testWidgets('nothing is reported $what', (tester) async {
        app.engine = engine;
        await _pump(tester, const SizedBox());
        app.positionChanged(const Duration(seconds: 60));
        await _moveTo(tester, 1);
        expect(_reports(), isEmpty);
        expect(_lines(), isEmpty);
      });
    }

    testWidgets('a track heard past its half is scrobbled to the server', (
      tester,
    ) async {
      app.engine = null;
      await _pump(tester, const SizedBox());
      await _moveTo(tester, 2);
      app.positionChanged(const Duration(seconds: 99));
      await tester.pumpAndSettle();
      expect(_scrobbles(), isEmpty);
      app.positionChanged(const Duration(seconds: 100));
      app.positionChanged(const Duration(seconds: 101));
      await tester.pumpAndSettle();
      expect(_scrobbles().single.queryParameters['id'], 'c');
    });
  });

  group('finding the engine', () {
    test('an engine without preferences shows what it has', () async {
      app
        ..engine = null
        ..api = _server(
          features: ['mixes'],
          failing: {'undertone/getPreferences'},
          code: 70,
        );
      await app.loadEngine();
      expect(app.has('mixes'), isTrue);
    });

    test('an engine whose upstream is slow stays shown', () async {
      app.api = _server(failing: {'undertone/getFeatures'});
      await app.loadEngine();
      expect(app.has('preferences'), isTrue);
    });

    test('the engine is looked up again when the network comes back', () async {
      var online = false;
      app
        ..engine = null
        ..api = _server(reachable: () => online);
      await app.loadEngine();
      expect(app.engine, isNull);
      app.networkChanged(const [ConnectivityResult.none]);
      online = true;
      app.networkChanged(const [ConnectivityResult.wifi]);
      await pumpEventQueue();
      expect(app.has('preferences'), isTrue);
    });
  });

  group('plays kept for later', () {
    testWidgets('a report that fails is kept and sent later', (tester) async {
      app.api = _server(failing: {'undertone/reportPlay'});
      await _pump(tester, const SizedBox());
      app.positionChanged(const Duration(seconds: 60));
      await _moveTo(tester, 1);
      final first = _reports().single.queryParameters['time'];
      expect(_lines(), hasLength(1));

      asked.clear();
      await app.flushPlays(_server());
      final q = _reports().single.queryParameters;
      expect(q['id'], 'a');
      expect(q['time'], first);
      expect(q['played'], '60');
      expect(_lines(), isEmpty);
    });

    testWidgets('an unreachable engine keeps every play', (tester) async {
      final offline = Subsonic(
        base: 'https://music.example.org',
        user: 'ann',
        password: 'sesame',
        client: MockClient((req) async {
          asked.add(req.url);
          throw http.ClientException('offline');
        }),
      );
      app
        ..queuePlay(offline.id, 'a', DateTime(2026, 12, 1), 60)
        ..queuePlay(offline.id, 'b', DateTime(2026, 12, 2), 60);
      await app.flushPlays(offline);
      expect(_lines(), hasLength(2));
    });

    test('a kept play keeps what recommended its song', () async {
      var online = false;
      final api = _server(reachable: () => online);
      app.queuePlay(api.id, 'a', DateTime(2026, 12, 1), 60, 'continuation');
      await app.flushPlays(api);
      expect((jsonDecode(_lines().single) as Json)['context'], 'continuation');

      online = true;
      asked.clear();
      await app.flushPlays(api);
      expect(_reports().single.queryParameters['context'], 'continuation');
      expect(_lines(), isEmpty);
    });

    test('a play kept before plays had a context is sent', () async {
      final api = _server();
      _pending.writeAsStringSync(
        '${jsonEncode({'server': api.id, 'id': 'old', 'time': 1764547200000, 'played': 60})}\n',
      );
      await app.flushPlays(api);
      final q = _reports().single.queryParameters;
      expect(q['id'], 'old');
      expect(q['played'], '60');
      expect(q.containsKey('context'), isFalse);
      expect(_lines(), isEmpty);
    });

    test('a corrupt line is dropped and the rest are sent', () async {
      final api = _server();
      app.queuePlay(api.id, 'a', DateTime(2026, 12, 1, 10), 60);
      _pending.writeAsStringSync('{"id":\n', mode: FileMode.append);
      app.queuePlay(api.id, 'b', DateTime(2026, 12, 1, 11), 45);
      await app.flushPlays(api);
      expect([for (final u in _reports()) u.queryParameters['id']], ['a', 'b']);
      expect(
        _reports().first.queryParameters['time'],
        '${DateTime(2026, 12, 1, 10).millisecondsSinceEpoch}',
      );
      expect(_lines(), isEmpty);
    });

    test('a cut-short last line does not take the next play with it', () async {
      final api = _server();
      _pending.writeAsStringSync('{"server":"x","id":');
      app.queuePlay(api.id, 'good', DateTime(2026, 12, 1, 11), 45);
      await app.flushPlays(api);
      expect([for (final u in _reports()) u.queryParameters['id']], ['good']);
      expect(_lines(), isEmpty);
    });

    testWidgets('plays an engine that is gone refuses are not kept', (
      tester,
    ) async {
      app.api = _server(failing: {'*'}, code: 70);
      await _pump(tester, const SizedBox());
      for (final i in [1, 2, 0, 1]) {
        app.positionChanged(const Duration(seconds: 100));
        await _moveTo(tester, i);
      }
      expect(_reports(), hasLength(4));
      expect(_lines(), isEmpty);
    });

    test(
      'a play the engine could not save is kept, and the rest wait',
      () async {
        final api = _server(failing: {'undertone/reportPlay'});
        app
          ..queuePlay(api.id, 'a', DateTime(2026, 12, 1), 60)
          ..queuePlay(api.id, 'b', DateTime(2026, 12, 2), 60);
        await app.flushPlays(api);
        expect(_reports(), hasLength(1));
        expect(_lines(), hasLength(2));
      },
    );

    for (final (what, prefs) in [
      ('recommendations', {'enabled': false}),
      ('learning from plays', {'learnPlays': false}),
    ]) {
      test(
        'kept plays wait while $what is off, and go once it is on',
        () async {
          final api = _server(preferences: prefs);
          app
            ..engine = null
            ..api = api
            ..queuePlay(api.id, 'a', DateTime(2026, 12, 1), 60);
          await app.loadEngine();
          app
            ..networkChanged(const [ConnectivityResult.none])
            ..networkChanged(const [ConnectivityResult.wifi]);
          await pumpEventQueue();
          expect(_reports(), isEmpty);
          expect(_lines(), hasLength(1));

          app.api = _server();
          await app.setEnginePref(enabled: true, learnPlays: true);
          await pumpEventQueue();
          expect(_reports().single.queryParameters['id'], 'a');
          expect(_lines(), isEmpty);
        },
      );
    }

    test('clearing the history drops the plays not sent yet', () {
      app.queuePlay(app.api!.id, 'x', DateTime(2026, 12, 1), 60);
      app.clearHistory();
      expect(_lines(), isEmpty);
    });

    testWidgets('a track playing when the app is killed is reported later', (
      tester,
    ) async {
      await _pump(tester, const SizedBox());
      app.positionChanged(const Duration(seconds: 30));
      // What the next run finds on its way up.
      app.recoverPlaying();
      final play = jsonDecode(_lines().single) as Json;
      expect(play['id'], 'a');
      expect(play['played'], 30);
      expect(play.containsKey('context'), isFalse);
      expect(_playing.existsSync(), isFalse);
    });

    testWidgets('a mix track playing when the app is killed keeps its mix', (
      tester,
    ) async {
      app
        ..queue = [Song.fromJson(_song('m'), context: 'mix')]
        ..index = -1
        ..indexChanged(0);
      await _pump(tester, const SizedBox());
      app.positionChanged(const Duration(seconds: 30));
      app.recoverPlaying();
      expect((jsonDecode(_lines().single) as Json)['context'], 'mix');
    });

    test('plays of another server stay in the file', () async {
      final ann = _server(), bob = _server(user: 'bob');
      app
        ..queuePlay(bob.id, 'b', DateTime(2026, 12, 1), 60)
        ..queuePlay(ann.id, 'a', DateTime(2026, 12, 1), 60);
      await app.flushPlays(ann);
      expect([for (final u in _reports()) u.queryParameters['id']], ['a']);
      expect(_lines(), hasLength(1));
      expect(jsonDecode(_lines().single), containsPair('server', bob.id));
    });
  });

  group('the recommendation settings', () {
    const rows = [
      'Recommendations',
      'Learn from what I play',
      'Learn from tracks I skip',
      'Use my favourites and ratings',
      'Listening history',
    ];

    testWidgets('they show the engine\'s preferences', (tester) async {
      await _pump(tester, const SettingsScreen());
      expect(find.text('RECOMMENDATIONS'), findsOneWidget);
      for (final row in rows) {
        expect(find.text(row), findsOneWidget, reason: row);
      }
      expect(find.text('Engine'), findsNothing);
    });

    testWidgets('toggling one sends that key only', (tester) async {
      app.api = _server(preferences: {'learnSkips': false});
      await _pump(tester, const SettingsScreen());
      await tester.tap(find.text('Learn from tracks I skip'));
      await tester.pumpAndSettle();
      final q = asked
          .singleWhere((u) => _method(u) == 'undertone/setPreferences')
          .queryParameters;
      expect(q['learnSkips'], 'false');
      for (final other in [
        'enabled',
        'learnPlays',
        'learnFavourites',
        'discovery',
      ]) {
        expect(q.containsKey(other), isFalse, reason: other);
      }
      expect(app.engine!.prefs.learnSkips, isFalse);
    });

    testWidgets('turned off, the group stays so it can be turned on', (
      tester,
    ) async {
      app.engine = _engine(enabled: false);
      app.api = _server(preferences: {'enabled': true});
      await _pump(tester, const SettingsScreen());
      expect(find.text('RECOMMENDATIONS'), findsOneWidget);
      await tester.tap(find.text('Recommendations'));
      await tester.pumpAndSettle();
      final q = asked
          .singleWhere((u) => _method(u) == 'undertone/setPreferences')
          .queryParameters;
      expect(q['enabled'], 'true');
      expect(app.has('preferences'), isTrue);
    });
  });
}
