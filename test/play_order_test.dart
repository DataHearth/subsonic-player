import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:just_audio/just_audio.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:subsonic_player/app.dart';
import 'package:subsonic_player/cache.dart';
import 'package:subsonic_player/subsonic.dart';
import 'package:subsonic_player/theme.dart';

// Apart from continuation_test.dart: the player's futures wait for a
// platform the tests do not have, and one left pending holds back the next
// change. A fresh player sets its state before it waits, so each test here
// changes it once, and in its own isolate from the other files.

Json _ok(Json payload) => {
  'subsonic-response': {'status': 'ok', 'version': '1.16.1', ...payload},
};

Json _song(String id) => {
  'id': id,
  'title': 'Song $id',
  'artist': 'Helloween',
  'duration': 200,
};

/// Every request a fake server got.
final asked = <Uri>[];

Iterable<Uri> _continuations() =>
    asked.where((u) => u.path.endsWith('/undertone/getContinuation.view'));

final _server = Subsonic(
  base: 'https://music.example.org',
  user: 'ann',
  password: 'sesame',
  client: MockClient((req) async {
    asked.add(req.url);
    return http.Response(
      jsonEncode(
        _ok({
          'songs': {
            'song': [_song('d'), _song('e')],
          },
        }),
      ),
      200,
    );
  }),
);

List<String> _ids() => [for (final s in app.queue) s.id];

Future<void> _pump(WidgetTester tester) async {
  await tester.pumpWidget(
    MaterialApp(
      scaffoldMessengerKey: messengerKey,
      theme: buildTheme(Brightness.dark),
      home: const Scaffold(body: SizedBox()),
    ),
  );
  await tester.pumpAndSettle();
}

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
    app
      ..api = _server
      ..engine = Engine(const {
        'continuation',
      }, EnginePrefs.fromJson(const {'enabled': true}))
      ..queue = [
        for (final id in ['a', 'b', 'c']) Song.fromJson(_song(id)),
      ]
      ..index = 0;
  });

  testWidgets('shuffled, the queue grows when the last track of the play '
      'order starts', (tester) async {
    await _pump(tester);
    final player = app.player;
    unawaited(
      player.addAudioSources([
        for (final id in ['a', 'b', 'c'])
          AudioSource.uri(Uri.parse('https://music.example.org/$id')),
      ]),
    );
    unawaited(player.setShuffleModeEnabled(true));
    await tester.pump();
    for (var i = 0; i < 20 && player.effectiveIndices.last == 2; i++) {
      unawaited(player.shuffle());
      await tester.pump();
    }
    final last = player.effectiveIndices.last;
    expect(last, isNot(2));

    await _moveTo(tester, 2);
    expect(_continuations(), isEmpty);
    await _moveTo(tester, last);
    expect(_continuations(), hasLength(1));
    expect(_ids(), ['a', 'b', 'c', 'd', 'e']);
  });

  testWidgets('nothing happens while the queue repeats', (tester) async {
    unawaited(app.player.setLoopMode(LoopMode.all));
    app
      ..queue = [
        for (final id in ['a', 'b', 'c']) Song.fromJson(_song(id)),
      ]
      ..index = 0;
    asked.clear();
    await _pump(tester);
    await _moveTo(tester, 2);
    expect(_continuations(), isEmpty);
  });

  testWidgets('a queue that loads ignores where the player was', (
    tester,
  ) async {
    asked.clear();
    await _pump(tester);
    unawaited(
      app.play([
        for (final id in ['a', 'b', 'c']) Song.fromJson(_song(id)),
      ]),
    );
    app.positionChanged(const Duration(seconds: 4));
    await _moveTo(tester, 2);
    expect(app.index, 0);
    expect(asked.where((u) => !u.path.contains('scrobble')), isEmpty);
  });

  test('songs added to a shuffled queue play after the others', () {
    final order = QueueOrder()
      ..insert(0, 5)
      ..shuffle(initialIndex: 0);
    final before = [...order.indices];
    order.insert(5, 2);
    expect(order.indices, [...before, 5, 6]);
  });
}
