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

/// A server with one album, and the engine methods of step one.
Subsonic _server() => Subsonic(
  base: 'https://music.example.org',
  user: 'ann',
  password: 'sesame',
  client: MockClient((req) async {
    final method = req.url.path
        .replaceFirst('/rest/', '')
        .replaceFirst(RegExp(r'\.view$'), '');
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
      _ => {
        'subsonic-response': {
          'status': 'failed',
          'error': {'code': 70, 'message': 'Not found'},
        },
      },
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
    expect(find.text('Keeper'), findsOneWidget);
    expect(
      find.byWidgetPredicate((w) => w is Tap && w.label == 'Switch profile'),
      findsNothing,
    );
  });

  testWidgets('home with the step-one engine shows mixes and not New to you', (
    tester,
  ) async {
    app.engine = _engine(_stepOne);
    await _pump(tester, const HomeScreen());
    expect(find.text('Made for you'), findsOneWidget);
    expect(find.text('Rediscover'), findsOneWidget);
    expect(find.text('Discovery'), findsOneWidget);
    expect(find.text('New to you'), findsNothing);
  });

  testWidgets('an engine found after the home opened shows its sections', (
    tester,
  ) async {
    await _pump(tester, const HomeScreen());
    expect(find.text('Made for you'), findsNothing);
    app
      ..engine = _engine(_stepOne)
      ..notifyListeners();
    await tester.pumpAndSettle();
    expect(find.text('Made for you'), findsOneWidget);
  });

  testWidgets(
    'settings without an engine has no Recommendations, Devices or Current profile row',
    (tester) async {
      await _pump(tester, const SettingsScreen());
      for (final row in [
        'RECOMMENDATIONS',
        'Engine',
        'Learn from what I play',
        'Suggest music outside my library',
        'DEVICES',
        'Cast and connected devices',
        'PROFILES',
        'Current profile',
      ]) {
        expect(find.text(row), findsNothing, reason: row);
      }
      await tester.scrollUntilVisible(find.text('Listening history'), 200);
      expect(find.text('Listening history'), findsOneWidget);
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
