import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:subsonic_player/app.dart';
import 'package:subsonic_player/home.dart';
import 'package:subsonic_player/settings.dart';
import 'package:subsonic_player/subsonic.dart';
import 'package:subsonic_player/theme.dart';
import 'package:subsonic_player/widgets.dart';

Json _ok(Json payload) => {
  'subsonic-response': {'status': 'ok', 'version': '1.16.1', ...payload},
};

final _album = {'id': 'al-1', 'name': 'Keeper', 'artist': 'Helloween'};

Json _failed(String message) => {
  'subsonic-response': {
    'status': 'failed',
    'error': {'code': 0, 'message': message},
  },
};

/// A server with one album, and the engine methods of step one; [undertone],
/// when given, is what every engine method answers instead.
Subsonic _server({Json? undertone}) => Subsonic(
  base: 'https://music.example.org',
  user: 'ann',
  password: 'sesame',
  client: MockClient((req) async {
    final method = req.url.path
        .replaceFirst('/rest/', '')
        .replaceFirst(RegExp(r'\.view$'), '');
    if (undertone != null && method.startsWith('undertone/')) {
      return http.Response(jsonEncode(undertone), 200);
    }
    final answer = switch (method) {
      'getAlbumList2' || 'undertone/getRediscover' => _ok({
        'albumList2': {
          'album': [_album],
        },
      }),
      'undertone/getMixes' => _ok({
        'mixes': {
          'mix': [
            {'id': 'daily-1', 'name': 'Power Metal', 'subtitle': 'Helloween'},
          ],
        },
      }),
      _ => _failed('Not found'),
    };
    return http.Response(jsonEncode(answer), 200);
  }),
);

Engine _engine(Set<String> features, {bool enabled = true}) =>
    Engine(features, EnginePrefs.fromJson({'enabled': enabled}));

const _stepOne = {
  'mixes',
  'rediscover',
  'similarAlbums',
  'continuation',
  'preferences',
};

Future<void> _pump(WidgetTester tester, Widget screen) async {
  await tester.pumpWidget(
    MaterialApp(
      scaffoldMessengerKey: messengerKey,
      theme: buildTheme(Brightness.dark),
      home: Scaffold(body: screen),
    ),
  );
  await tester.pumpAndSettle();
}

/// Builds every row of a lazy list such as the settings page.
void _tall(WidgetTester tester) {
  tester.view
    ..physicalSize = const Size(800, 4000)
    ..devicePixelRatio = 1;
  addTearDown(tester.view.reset);
}

/// The top-level declarations of a Dart file, each with the comments and
/// annotations above it.
List<(int, List<String>)> _declarations(List<String> lines) {
  bool starts(String l) =>
      l.isNotEmpty &&
      !l.startsWith(RegExp(r'[\s})\]]')) &&
      !l.startsWith('//') &&
      !l.startsWith('@') &&
      !l.startsWith(RegExp(r'(import|export|library|part) '));
  final begins = <int>[];
  for (var i = 0; i < lines.length; i++) {
    if (!starts(lines[i])) continue;
    var b = i;
    while (b > 0 && RegExp(r'^(//|@)').hasMatch(lines[b - 1])) {
      b--;
    }
    begins.add(b);
  }
  return [
    for (var k = 0; k < begins.length; k++)
      (
        begins[k],
        lines.sublist(
          begins[k],
          k + 1 < begins.length ? begins[k + 1] : lines.length,
        ),
      ),
  ];
}

void main() {
  setUpAll(() async {
    SharedPreferences.setMockInitialValues({});
    app.prefs = await SharedPreferences.getInstance();
  });

  setUp(() {
    app.api = _server();
    app.engine = null;
  });

  test('has is false without an engine, and for a feature the engine does not list', () {
    expect(app.has('mixes'), isFalse);
    app.engine = _engine(_stepOne);
    expect(app.has('mixes'), isTrue);
    expect(app.has('outside'), isFalse);
  });

  test('has is false when preferences say disabled', () {
    app.engine = _engine(_stepOne, enabled: false);
    expect(app.has('mixes'), isFalse);
    expect(app.has('preferences'), isFalse);
  });

  testWidgets('home without an engine shows no engine section', (tester) async {
    await _pump(tester, const HomeScreen());
    for (final title in [
      'Made for you',
      'New to you',
      'Rediscover',
      'Discovery',
    ]) {
      expect(find.text(title), findsNothing, reason: title);
    }
    expect(find.text('Liked songs'), findsOneWidget);
    for (final title in ['Recently added', 'Most played', 'Random picks']) {
      expect(find.text(title), findsOneWidget, reason: title);
    }
    expect(find.text('Keeper'), findsNWidgets(4));
    expect(
      find.byWidgetPredicate((w) => w is Tap && w.label == 'Switch profile'),
      findsNothing,
    );
  });

  testWidgets('pulling the home down asks the server again', (tester) async {
    var asked = 0;
    app.api = Subsonic(
      base: 'https://music.example.org',
      user: 'ann',
      password: 'sesame',
      client: MockClient((req) async {
        asked++;
        return http.Response(jsonEncode(_failed('Not found')), 200);
      }),
    );
    await _pump(tester, const Pull(child: HomeScreen()));
    final before = asked;
    await tester.fling(find.byType(Pull), const Offset(0, 400), 1000);
    await tester.pumpAndSettle();
    expect(asked, greaterThan(before));

    final again = asked;
    final finger = await tester.startGesture(
      tester.getCenter(find.byType(Pull)),
    );
    for (var i = 0; i < 20; i++) {
      await finger.moveBy(Offset(0, i < 16 ? 25 : -25));
      await tester.pump();
    }
    await finger.up();
    await tester.pumpAndSettle();
    expect(asked, again, reason: 'the finger came back up before letting go');
  });

  testWidgets(
    'home with the step-one engine shows its sections and not New to you',
    (tester) async {
      app.engine = _engine(_stepOne);
      await _pump(tester, const HomeScreen());
      expect(find.text('Rediscover'), findsOneWidget);
      expect(find.text('Discovery'), findsOneWidget);
      expect(find.text('New to you'), findsNothing);
    },
  );

  for (final (what, undertone) in [
    ('fails', _failed('engine broke')),
    (
      'is empty',
      _ok({
        'albumList2': {'album': <Json>[]},
        'mixes': {'mix': <Json>[]},
      }),
    ),
  ]) {
    testWidgets('home hides an engine section whose answer $what', (
      tester,
    ) async {
      app
        ..api = _server(undertone: undertone)
        ..engine = _engine(_stepOne);
      await _pump(tester, const HomeScreen());
      for (final text in [
        'Made for you',
        'Mixes and radios',
        'Rediscover',
        'engine broke',
      ]) {
        expect(find.text(text), findsNothing, reason: text);
      }
      expect(find.byType(SnackBar), findsNothing);
      expect(find.text('Discovery'), findsOneWidget);
      expect(find.text('Recently added'), findsOneWidget);
      expect(find.text('Keeper'), findsNWidgets(4));
    });
  }

  testWidgets('made for you shows the tuned radios of an engine with them', (
    tester,
  ) async {
    app.engine = _engine({'radios'});
    await _pump(tester, const HomeScreen());
    expect(find.text('Made for you'), findsOneWidget);
  });

  testWidgets('an engine found after the home opened shows its sections', (
    tester,
  ) async {
    await _pump(tester, const HomeScreen());
    expect(find.text('Rediscover'), findsNothing);
    app
      ..engine = _engine(_stepOne)
      ..notifyListeners();
    await tester.pumpAndSettle();
    expect(find.text('Rediscover'), findsOneWidget);
  });

  const engineRows = [
    'RECOMMENDATIONS',
    'Recommendations',
    'Learn from what I play',
    'Learn from tracks I skip',
    'Use my favourites and ratings',
    'Suggest music outside my library',
    'DEVICES',
    'Cast and connected devices',
    'Let my other devices control this one',
    'PROFILES',
    'Current profile',
  ];

  testWidgets(
    'settings without an engine has no Recommendations, Devices or Current profile row',
    (tester) async {
      _tall(tester);
      await _pump(tester, const SettingsScreen());
      expect(find.text('Undertone'), findsOneWidget, reason: 'all rows built');
      for (final row in engineRows) {
        expect(find.text(row), findsNothing, reason: row);
      }
      expect(find.text('HISTORY'), findsOneWidget);
      expect(find.text('Listening history'), findsOneWidget);
    },
  );

  testWidgets('settings with an engine shows the rows of its features', (
    tester,
  ) async {
    app.engine = _engine({'preferences', 'outside', 'devices', 'profiles'});
    _tall(tester);
    await _pump(tester, const SettingsScreen());
    for (final row in engineRows) {
      expect(find.text(row), findsOneWidget, reason: row);
    }
    expect(find.text('HISTORY'), findsNothing);
    expect(find.text('Listening history'), findsOneWidget);
  });

  test(
    'a kept engine stays while offline, and goes once the server has none',
    () async {
      final dir = Directory.systemTemp.createTempSync();
      addTearDown(() => dir.deleteSync(recursive: true));
      var extensions = ['formPost', 'undertone'];
      var online = true;
      http.Response? gateway;
      Subsonic open() =>
          Subsonic(
              base: 'https://music.example.org',
              user: 'ann',
              password: 'sesame',
              client: MockClient((req) async {
                if (!online) throw http.ClientException('offline');
                if (gateway != null) return gateway;
                final method = req.url.path
                    .replaceFirst('/rest/', '')
                    .replaceFirst(RegExp(r'\.view$'), '');
                final answer = switch (method) {
                  'getOpenSubsonicExtensions' => _ok({
                    'openSubsonicExtensions': [
                      for (final name in extensions)
                        {
                          'name': name,
                          'versions': [1],
                        },
                    ],
                  }),
                  'undertone/getFeatures' => _ok({
                    'features': _stepOne.toList(),
                  }),
                  'undertone/getPreferences' => _ok({
                    'preferences': {'enabled': true},
                  }),
                  _ => _ok({}),
                };
                return http.Response(jsonEncode(answer), 200);
              }),
            )
            ..keep = dir
            // As the app wires every server it uses.
            ..onFresh = () => app.fresh.value++;

      app.api = open();
      await app.loadEngine();
      expect(app.has('mixes'), isTrue);

      online = false;
      app
        ..api = open()
        ..engine = null;
      await app.loadEngine();
      expect(app.has('mixes'), isTrue, reason: 'offline, the kept answer');
      await pumpEventQueue();
      expect(app.has('mixes'), isTrue, reason: 'unreachable is not gone');

      // A reverse proxy in front of a restarting server, then an engine
      // whose upstream is down.
      online = true;
      for (final down in [
        http.Response('<html>Bad Gateway</html>', 502),
        http.Response(jsonEncode(_failed('Upstream unreachable')), 502),
      ]) {
        gateway = down;
        app
          ..api = open()
          ..engine = null;
        await app.loadEngine();
        await pumpEventQueue();
        expect(app.has('mixes'), isTrue, reason: down.body);
      }
      gateway = null;

      online = true;
      extensions = ['formPost'];
      app
        ..api = open()
        ..engine = null;
      await app.loadEngine();
      expect(app.has('mixes'), isTrue, reason: 'the kept answer comes first');
      await pumpEventQueue();
      expect(app.has('mixes'), isFalse, reason: 'the fresh answer has none');
      expect(app.engine, isNull);
    },
  );

  test('no not-wired toast is reachable without an engine', () {
    final unguarded = <String>[];
    for (final file in Directory('lib').listSync().whereType<File>()) {
      final name = file.uri.pathSegments.last;
      if (!name.endsWith('.dart') || name == 'unwired.dart') continue;
      if (name == 'app.dart') continue;
      final lines = file.readAsLinesSync();
      final declarations = _declarations(lines);
      for (var i = 0; i < lines.length; i++) {
        if (!lines[i].contains('unwired(') && !lines[i].contains('UNWIRED')) {
          continue;
        }
        final (_, body) = declarations.lastWhere(
          (d) => d.$1 <= i,
          orElse: () => (0, const <String>[]),
        );
        if (!body.any((l) => l.contains('has('))) {
          unguarded.add('$name:${i + 1}: ${lines[i].trim()}');
        }
      }
    }
    expect(unguarded, isEmpty);
  });
}
